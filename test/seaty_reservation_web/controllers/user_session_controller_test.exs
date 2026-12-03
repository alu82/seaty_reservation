defmodule SeatyReservationWeb.UserSessionControllerTest do
  use SeatyReservationWeb.ConnCase

  import SeatyReservation.UsersFixtures
  alias SeatyReservation.Users

  defmodule UnavailableMailer do
    use Swoosh.Adapter

    def deliver(_email, _config) do
      for caller <- List.wrap(Process.get(:"$callers")), do: send(caller, :smtp_failed)
      {:error, :unavailable}
    end
  end

  test "SMTP failure keeps the response generic and allows another request", %{conn: conn} do
    config = Application.fetch_env!(:seaty_reservation, SeatyReservation.Mailer)
    on_exit(fn -> Application.put_env(:seaty_reservation, SeatyReservation.Mailer, config) end)

    Application.put_env(:seaty_reservation, SeatyReservation.Mailer, adapter: UnavailableMailer)
    user = user_fixture(%{role: :editor})
    requested = post(conn, ~p"/users/log_in", user: %{email: user.email})

    assert_receive :smtp_failed
    assert redirected_to(requested) == ~p"/users/log_in/code"
    assert html_response(get(requested, ~p"/users/log_in/code"), 200) =~ "If a code can be sent"

    Application.put_env(:seaty_reservation, SeatyReservation.Mailer, config)
    retry = post(requested, ~p"/users/log_in", user: %{email: user.email})
    code = receive_sign_in_code()
    assert redirected_to(post(retry, ~p"/users/log_in/code", user: %{sign_in_code: code})) == ~p"/events"
  end

  test "the password and registration routes are gone", %{conn: conn} do
    refute html_response(get(conn, ~p"/users/log_in"), 200) =~ "password"

    for {method, path} <- [
          {:get, "/users/register"},
          {:post, "/users/register"},
          {:get, "/users/reset_password/old"},
          {:get, "/users/confirm/old"},
          {:get, "/users/settings/confirm_email/old"}
        ] do
      assert response(dispatch(conn, @endpoint, method, path), 404)
    end
  end

  test "a valid code signs in on the requesting browser and resumes navigation", %{conn: conn} do
    user = user_fixture(%{role: :reader})
    conn = get(conn, ~p"/productions")
    assert redirected_to(conn) == ~p"/users/log_in"

    requested = post(conn, ~p"/users/log_in", user: %{email: user.email})
    code = receive_sign_in_code()
    assert redirected_to(requested) == ~p"/users/log_in/code"
    page = html_response(get(requested, ~p"/users/log_in/code"), 200)
    assert page =~ "Six-digit code"
    assert page =~ "one-time-code"

    other_browser = post(build_conn(), ~p"/users/log_in/code", user: %{sign_in_code: code})
    assert redirected_to(other_browser) == ~p"/users/log_in"

    signed_in = post(requested, ~p"/users/log_in/code",
      user: %{sign_in_code: code, remember_me: "true"}
    )

    assert redirected_to(signed_in) == ~p"/productions"
    assert signed_in.resp_cookies["_seaty_reservation_web_user_remember_me"]
    refute get_session(signed_in, :sign_in_binding)
    assert Users.get_user!(user.id).confirmed_at
    assert html_response(get(signed_in, ~p"/productions"), 200)

    replay = post(requested, ~p"/users/log_in/code", user: %{sign_in_code: code})
    assert html_response(replay, 200) =~ "invalid or has expired"
    refute get_session(replay, :user_token)
  end

  test "unknown and guest-level accounts get the same response and no code email", %{conn: conn} do
    guest = user_fixture()

    for email <- [guest.email, "unknown@example.com"] do
      requested = post(conn, ~p"/users/log_in", user: %{email: email})
      assert redirected_to(requested) == ~p"/users/log_in/code"
      assert html_response(get(requested, ~p"/users/log_in/code"), 200) =~ "If a code can be sent"
    end

    refute_receive {:email, _}
  end
end
