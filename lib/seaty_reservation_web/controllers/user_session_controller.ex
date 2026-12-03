defmodule SeatyReservationWeb.UserSessionController do
  use SeatyReservationWeb, :controller

  alias SeatyReservation.Users
  alias SeatyReservationWeb.UserAuth

  plug :prevent_caching when action in [:new, :create, :code, :verify]

  def new(conn, _params), do: render(conn, :new)

  def create(conn, %{"user" => %{"email" => email}}) when is_binary(email) do
    email = String.trim(email)

    if email != "" and String.length(email) <= 160 do
      binding = get_session(conn, :sign_in_binding) || :crypto.strong_rand_bytes(32)
      Users.request_sign_in_code(email, binding)

      conn
      |> put_session(:sign_in_binding, binding)
      |> put_session(:sign_in_email, email)
      |> redirect(to: ~p"/users/log_in/code")
    else
      invalid_email(conn)
    end
  end

  def create(conn, _params), do: invalid_email(conn)

  def code(conn, _params) do
    case get_session(conn, :sign_in_email) do
      nil -> redirect(conn, to: ~p"/users/log_in")
      email -> render(conn, :code, email: email, error_message: nil)
    end
  end

  def verify(conn, %{"user" => %{"sign_in_code" => code}} = params) when is_binary(code) do
    email = get_session(conn, :sign_in_email)
    binding = get_session(conn, :sign_in_binding)

    case email && binding && Users.verify_sign_in_code(email, binding, String.trim(code)) do
      {:ok, token} -> UserAuth.log_in_user(conn, token, params["user"])
      _ -> invalid_code(conn)
    end
  end

  def verify(conn, _params), do: invalid_code(conn)

  def delete(conn, _params) do
    conn
    |> put_flash(:info, "Logged out successfully.")
    |> UserAuth.log_out_user()
  end

  defp invalid_email(conn) do
    conn |> put_flash(:error, "Enter a valid email address.") |> redirect(to: ~p"/users/log_in")
  end

  defp invalid_code(conn) do
    case get_session(conn, :sign_in_email) do
      nil -> redirect(conn, to: ~p"/users/log_in")
      email -> render(conn, :code, email: email, error_message: "That code is invalid or has expired.")
    end
  end

  defp prevent_caching(conn, _opts), do: put_resp_header(conn, "cache-control", "no-store")
end
