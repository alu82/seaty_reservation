defmodule SeatyReservation.Users do
  @moduledoc "Staff accounts, email-code authentication, and sessions."

  import Ecto.Query
  import Ecto.Changeset, only: [change: 2, changed?: 2, validate_inclusion: 3]
  require Logger

  alias SeatyReservation.Repo
  alias SeatyReservation.Users.{SignInCode, User, UserNotifier, UserToken}

  @staff_roles User.staff_roles()
  @code_lifetime 10 * 60
  @request_window 15 * 60
  @request_limit 3
  @attempt_limit 5

  def get_user_by_email(email) when is_binary(email), do: Repo.get_by(User, email: email)
  def get_user!(id), do: Repo.get!(User, id)
  def get_user(id), do: Repo.get(User, id)
  def list_users, do: Repo.all(User)
  def create_user(attrs), do: %User{} |> User.admin_changeset(attrs) |> Repo.insert()
  def change_user(%User{} = user, attrs \\ %{}), do: User.admin_changeset(user, attrs)

  def invite_user(attrs, sign_in_url) do
    changeset = %User{role: nil} |> change_user(attrs) |> validate_inclusion(:role, @staff_roles)

    with {:ok, user} <- Repo.insert(changeset) do
      {:ok, user, UserNotifier.deliver_invitation(user, sign_in_url)}
    end
  end

  def bootstrap_admin(email) do
    Repo.transaction(fn ->
      if Repo.exists?(from user in User, where: user.role == :admin) do
        :already_exists
      else
        case create_user(%{email: email, role: :admin}) do
          {:ok, user} -> user
          {:error, changeset} -> Repo.rollback(changeset)
        end
      end
    end, mode: :immediate)
  end

  def update_user(%User{} = user, attrs) do
    Repo.transaction(fn ->
      changeset = user.id |> get_user!() |> change_user(attrs)
      email_changed = changed?(changeset, :email)
      changeset = if email_changed, do: change(changeset, confirmed_at: nil), else: changeset

      case Repo.update(changeset) do
        {:ok, updated} ->
          if email_changed or changed?(changeset, :role), do: revoke_credentials(updated)
          updated

        {:error, changeset} ->
          Repo.rollback(changeset)
      end
    end, mode: :immediate)
  end

  def delete_user(%User{} = user), do: Repo.delete(user)

  def request_sign_in_code(email, browser_binding) do
    result = Repo.transaction(fn ->
      case get_user_by_email(email) do
        %User{role: role} = user when role in @staff_roles -> issue_code(user, browser_binding)
        _ -> :ignored
      end
    end, mode: :immediate)

    case result do
      {:ok, {user, code}} -> deliver_sign_in_code(user, code)
      {:ok, :ignored} -> :ok
      {:error, _} -> Logger.warning("Could not issue staff sign-in code")
    end

    :ok
  end

  defp issue_code(user, browser_binding) do
    now = NaiveDateTime.utc_now(:second)
    cutoff = NaiveDateTime.add(now, -@request_window, :second)
    Repo.delete_all(SignInCode.older_than(cutoff))
    user_codes = SignInCode.for_user(user.id)

    if Repo.aggregate(user_codes, :count) < @request_limit do
      code = random_code()
      binding = :crypto.hash(:sha256, browser_binding)
      user_codes |> SignInCode.for_browser(binding) |> invalidate_codes()

      Repo.insert!(%SignInCode{
        user_id: user.id,
        browser_binding: binding,
        digest: code_digest(user.id, binding, code),
        inserted_at: now
      })

      {user, code}
    else
      :ignored
    end
  end

  defp random_code do
    <<number::unsigned-24>> = :crypto.strong_rand_bytes(3)

    if number < 16_000_000 do
      number |> rem(1_000_000) |> Integer.to_string() |> String.pad_leading(6, "0")
    else
      random_code()
    end
  end

  defp code_digest(user_id, binding, code) do
    secret = SeatyReservationWeb.Endpoint.config(:secret_key_base)
    key = :crypto.mac(:hmac, :sha256, secret, "staff-sign-in-code-v1")
    :crypto.mac(:hmac, :sha256, key, [Integer.to_string(user_id), binding, code])
  end

  defp deliver_sign_in_code(user, code) do
    case Task.Supervisor.start_child(SeatyReservation.AuthMailSupervisor, fn ->
      case UserNotifier.deliver_sign_in_code(user, code) do
        {:ok, _} -> :ok
        {:error, _} -> Logger.warning("Could not deliver staff sign-in code")
      end
    end) do
      {:ok, _} -> :ok
      {:error, _} -> Logger.warning("Could not schedule staff sign-in email")
    end
  end

  def verify_sign_in_code(email, browser_binding, code) when is_binary(code) do
    binding = :crypto.hash(:sha256, browser_binding)

    result = Repo.transaction(fn ->
      with %User{role: role} = user when role in @staff_roles <- get_user_by_email(email),
           %SignInCode{} = challenge <- active_code(user.id, binding) do
        verify_challenge(user, challenge, binding, code)
      else
        _ -> :invalid
      end
    end, mode: :immediate)

    case result do
      {:ok, {:session, token}} -> {:ok, token}
      _ -> :error
    end
  end

  defp active_code(user_id, binding) do
    cutoff = NaiveDateTime.add(NaiveDateTime.utc_now(:second), -@code_lifetime, :second)

    user_id
    |> SignInCode.for_user()
    |> SignInCode.for_browser(binding)
    |> SignInCode.active()
    |> where([code], code.inserted_at > ^cutoff and code.attempts < @attempt_limit)
    |> Repo.one()
  end

  defp verify_challenge(user, challenge, binding, code) do
    if byte_size(code) == 6 and
         Plug.Crypto.secure_compare(challenge.digest, code_digest(user.id, binding, code)) do
      Repo.update!(change(challenge, digest: nil))

      if is_nil(user.confirmed_at), do: user |> User.confirm_changeset() |> Repo.update!()

      {:session, insert_session(user)}
    else
      Repo.update!(change(challenge, attempts: challenge.attempts + 1))
      :invalid
    end
  end

  def generate_user_session_token(%User{email: email, role: role} = user) do
    Repo.transaction(fn ->
      case Repo.get(User, user.id) do
        %User{email: ^email, role: ^role} -> insert_session(user)
        _ -> Repo.rollback(:stale_user)
      end
    end, mode: :immediate)
    |> case do
      {:ok, token} -> token
      {:error, :stale_user} -> nil
    end
  end

  defp insert_session(user) do
    {token, user_token} = UserToken.build_session_token(user)
    Repo.insert!(user_token)
    token
  end

  def get_user_by_session_token(token) do
    {:ok, query} = UserToken.verify_session_token_query(token)
    Repo.one(query)
  end

  def delete_user_session_token(token) do
    Repo.delete_all(UserToken.by_token_and_context_query(token, "session"))
    :ok
  end

  def revoke_user_sessions(%User{} = user) do
    {:ok, :ok} = Repo.transaction(fn -> revoke_credentials(user) end, mode: :immediate)
    :ok
  end

  defp revoke_credentials(user) do
    Repo.delete_all(UserToken.by_user_and_contexts_query(user, :all))
    user.id |> SignInCode.for_user() |> invalidate_codes()
    :ok
  end

  defp invalidate_codes(query) do
    query |> SignInCode.active() |> Repo.update_all(set: [digest: nil])
  end
end
