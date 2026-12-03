defmodule SeatyReservation.Users.SignInCode do
  use Ecto.Schema
  import Ecto.Query

  schema "user_sign_in_codes" do
    belongs_to :user, SeatyReservation.Users.User
    field :browser_binding, :binary, redact: true
    field :digest, :binary, redact: true
    field :attempts, :integer, default: 0

    timestamps(updated_at: false)
  end

  def for_user(user_id), do: from(code in __MODULE__, where: code.user_id == ^user_id)

  def for_browser(query, binding) do
    from code in query, where: code.browser_binding == ^binding
  end

  def active(query) do
    from code in query, where: not is_nil(code.digest)
  end

  def older_than(cutoff) do
    from code in __MODULE__, where: code.inserted_at <= ^cutoff
  end
end
