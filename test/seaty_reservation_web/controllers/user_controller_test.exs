defmodule SeatyReservationWeb.UserControllerTest do
  use SeatyReservationWeb.ConnCase

  alias SeatyReservation.Users

  import SeatyReservation.UsersFixtures

  @remember_me_cookie "_seaty_reservation_web_user_remember_me"
  @create_attrs %{email: "test@example.com", password: "password123456789012", role: :user}
  @update_attrs %{email: "updated@example.com", role: :editor}
  @invalid_attrs %{email: nil}

  describe "index" do
    test "lists all users", %{conn: conn} do
      conn =
        conn
        |> admin_conn()
        |> get(~p"/users")

      document = conn |> html_response(200) |> Floki.parse_document!()
      assert [heading] = Floki.find(document, "main header h1")
      assert heading |> Floki.text() |> String.trim() == "Users"
      assert [_] = Floki.find(document, "#users [popovertarget] .hero-ellipsis-horizontal")
      assert [_] = Floki.find(document, "#users [role=menu] a[href$='/edit']")
      assert Floki.find(document, "#users td:last-child > div > a, #users [data-method=delete]") == []
    end
  end

  describe "new user" do
    test "renders form", %{conn: conn} do
      conn =
        conn
        |> admin_conn()
        |> get(~p"/users/new")

      assert html_response(conn, 200) =~ "New user"
    end
  end

  describe "create user" do
    test "redirects to show when data is valid", %{conn: conn} do
      conn =
        conn
        |> admin_conn()
        |> post(~p"/users", user: @create_attrs)

      assert %{id: id} = redirected_params(conn)
      assert redirected_to(conn) == ~p"/users/#{id}"

      conn = get(conn, ~p"/users/#{id}")
      assert html_response(conn, 200) =~ "User #{id}"
    end

    test "renders errors when data is invalid", %{conn: conn} do
      conn =
        conn
        |> admin_conn()
        |> post(~p"/users", user: @invalid_attrs)

      assert html_response(conn, 200) =~ "New user"
    end
  end

  describe "edit user" do
    setup [:create_user]

    test "renders form for editing chosen user", %{conn: conn, user: user} do
      conn =
        conn
        |> admin_conn()
        |> get(~p"/users/#{user}/edit")

      page = html_response(conn, 200)
      assert page =~ "Edit user"
      document = Floki.parse_document!(page)
      assert [_] = Floki.find(document, "details button[data-method=delete][data-to='/users/#{user.id}']")
      assert Floki.attribute(document, "details [data-method=delete]", "data-confirm") ==
               ["Delete this user? This cannot be undone."]

      assert Floki.attribute(document, "button[data-to='/users/#{user.id}/sessions']", "data-confirm") ==
               ["Sign this user out on every device?"]
    end
  end

  test "changing a password revokes sessions, remember-me cookies and reset links" do
    user = user_fixture(%{role: :admin})
    session = log_in_user(build_conn(), user)

    remembered =
      post(build_conn(), ~p"/users/log_in",
        user: %{email: user.email, password: valid_user_password(), remember_me: "true"}
      )

    signed_cookie = remembered.resp_cookies[@remember_me_cookie].value
    remember_me = put_req_cookie(build_conn(), @remember_me_cookie, signed_cookie)

    reset_token =
      extract_user_token(fn url ->
        Users.deliver_user_reset_password_instructions(user, url)
      end)

    assert html_response(get(session, ~p"/users"), 200)
    assert html_response(get(remember_me, ~p"/users"), 200)
    assert html_response(get(build_conn(), ~p"/users/reset_password/#{reset_token}"), 200)

    admin = admin_conn(build_conn())
    new_password = "new valid admin password"
    updated = patch(admin, ~p"/users/#{user}", user: %{password: new_password})
    assert redirected_to(updated) == ~p"/users/#{user}"
    assert html_response(get(updated, ~p"/users"), 200)

    assert redirected_to(get(session, ~p"/users")) == ~p"/users/log_in"
    assert redirected_to(get(remember_me, ~p"/users")) == ~p"/users/log_in"

    reset =
      put(build_conn(), ~p"/users/reset_password/#{reset_token}",
        user: %{password: "another valid password", password_confirmation: "another valid password"}
      )

    assert redirected_to(reset) == ~p"/"
    assert Users.get_user_by_email_and_password(user.email, new_password)
    refute Users.get_user_by_email_and_password(user.email, valid_user_password())

    fresh_login =
      post(build_conn(), ~p"/users/log_in", user: %{email: user.email, password: new_password})

    assert html_response(get(fresh_login, ~p"/users"), 200)
  end

  test "a promotion requires a new sign-in" do
    user = user_fixture()
    session = log_in_user(build_conn(), user)
    update = patch(admin_conn(build_conn()), ~p"/users/#{user}", user: %{role: :admin})

    assert redirected_to(update) == ~p"/users/#{user}"
    assert redirected_to(get(session, ~p"/users")) == ~p"/users/log_in"
    assert html_response(get(log_in_user(build_conn(), Users.get_user!(user.id)), ~p"/users"), 200)
  end

  test "only admins can revoke all sessions while keeping account links valid" do
    user = user_fixture(%{role: :admin})
    session = log_in_user(build_conn(), user)
    second_token = Users.generate_user_session_token(user)
    path = ~p"/users/#{user}/sessions"

    reset_token =
      extract_user_token(fn url ->
        Users.deliver_user_reset_password_instructions(user, url)
      end)

    assert redirected_to(delete(build_conn(), path)) == ~p"/users/log_in"
    assert redirected_to(delete(editor_conn(build_conn()), path)) == ~p"/"
    assert html_response(get(session, ~p"/users"), 200)

    revoked = delete(admin_conn(build_conn()), path)
    assert redirected_to(revoked) == ~p"/users/#{user}/edit"
    assert redirected_to(get(session, ~p"/users")) == ~p"/users/log_in"
    refute Users.get_user_by_session_token(second_token)
    assert html_response(get(build_conn(), ~p"/users/reset_password/#{reset_token}"), 200)
    assert redirected_to(delete(revoked, path)) == ~p"/users/#{user}/edit"
  end

  describe "update user" do
    setup [:create_user]

    test "redirects when data is valid", %{conn: conn, user: user} do
      conn =
        conn
        |> admin_conn()
        |> put(~p"/users/#{user}", user: @update_attrs)

      assert redirected_to(conn) == ~p"/users/#{user}"

      conn = get(conn, ~p"/users/#{user}")
      assert html_response(conn, 200)
    end

    test "renders errors when data is invalid", %{conn: conn, user: user} do
      conn =
        conn
        |> admin_conn()
        |> put(~p"/users/#{user}", user: @invalid_attrs)

      assert html_response(conn, 200) =~ "Edit user"
    end
  end

  describe "delete user" do
    setup [:create_user]

    test "deletes chosen user", %{conn: conn, user: user} do
      conn =
        conn
        |> admin_conn()
        |> delete(~p"/users/#{user}")

      assert redirected_to(conn) == ~p"/users"

      assert_error_sent 404, fn ->
        get(conn, ~p"/users/#{user}")
      end
    end
  end

  defp create_user(_) do
    user = user_fixture()
    %{user: user}
  end
end
