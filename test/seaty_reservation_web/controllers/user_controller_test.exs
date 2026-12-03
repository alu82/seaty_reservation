defmodule SeatyReservationWeb.UserControllerTest do
  use SeatyReservationWeb.ConnCase

  alias SeatyReservation.Users

  import SeatyReservation.UsersFixtures

  @create_attrs %{email: "test@example.com", role: :editor}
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
      assert [_] = Floki.find(document, "body > nav > ul a[href='/users'][aria-current=page]")
      assert [_] = Floki.find(document, "#users [popovertarget] .hero-ellipsis-horizontal")
      assert [_] = Floki.find(document, "#users [role=menu] a[href$='/edit']")
      assert Floki.find(document, "#users td:last-child > div > a, #users [data-method=delete]") == []
    end
  end

  test "editors cannot open user forms or invite staff", %{conn: conn} do
    editor = editor_conn(conn)
    assert redirected_to(get(editor, ~p"/users/new")) == ~p"/"
    assert redirected_to(post(editor, ~p"/users", user: @create_attrs)) == ~p"/"
    refute Users.get_user_by_email(@create_attrs.email)
  end

  describe "new user" do
    test "renders form", %{conn: conn} do
      conn =
        conn
        |> admin_conn()
        |> get(~p"/users/new")

      assert html_response(conn, 200) =~ "New user"
      refute html_response(conn, 200) =~ ~s(type="password")
    end
  end

  describe "create user" do
    test "redirects to show when data is valid", %{conn: conn} do
      conn =
        conn
        |> admin_conn()
        |> post(~p"/users", user: @create_attrs)

      assert_receive {:email, %{subject: "You’re invited to SeatyReservation", text_body: body}}
      assert body =~ "/users/log_in"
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
      refute page =~ ~s(type="password")
      document = Floki.parse_document!(page)
      assert [_] = Floki.find(document, "details button[data-method=delete][data-to='/users/#{user.id}']")
      assert Floki.attribute(document, "details [data-method=delete]", "data-confirm") ==
               ["Delete this user? This cannot be undone."]

      assert Floki.attribute(document, "button[data-to='/users/#{user.id}/sessions']", "data-confirm") ==
               ["Sign this user out on every device?"]
    end
  end

  test "changing an address clears confirmation and revokes sessions and pending codes" do
    user = user_fixture(%{role: :admin})
    binding = "browser"
    Users.request_sign_in_code(user.email, binding)
    assert {:ok, _} = Users.verify_sign_in_code(user.email, binding, receive_sign_in_code())
    assert Users.get_user!(user.id).confirmed_at

    session = log_in_user(build_conn(), user)
    Users.request_sign_in_code(user.email, binding)
    pending_code = receive_sign_in_code()

    updated = patch(admin_conn(build_conn()), ~p"/users/#{user}", user: %{email: "new@example.com"})
    assert redirected_to(updated) == ~p"/users/#{user}"
    assert redirected_to(get(session, ~p"/users")) == ~p"/users/log_in"
    refute Users.get_user!(user.id).confirmed_at
    assert :error = Users.verify_sign_in_code(user.email, binding, pending_code)
    assert :error = Users.verify_sign_in_code("new@example.com", binding, pending_code)
  end

  test "a promotion requires a new sign-in" do
    user = user_fixture()
    session = log_in_user(build_conn(), user)
    update = patch(admin_conn(build_conn()), ~p"/users/#{user}", user: %{role: :admin})

    assert redirected_to(update) == ~p"/users/#{user}"
    assert redirected_to(get(session, ~p"/users")) == ~p"/users/log_in"
    assert html_response(get(log_in_user(build_conn(), Users.get_user!(user.id)), ~p"/users"), 200)
  end

  test "only admins can revoke all sessions and outstanding sign-in codes" do
    user = user_fixture(%{role: :admin})
    session = log_in_user(build_conn(), user)
    second_token = Users.generate_user_session_token(user)
    path = ~p"/users/#{user}/sessions"

    Users.request_sign_in_code(user.email, "browser")
    code = receive_sign_in_code()

    assert redirected_to(delete(build_conn(), path)) == ~p"/users/log_in"
    assert redirected_to(delete(editor_conn(build_conn()), path)) == ~p"/"
    assert html_response(get(session, ~p"/users"), 200)

    revoked = delete(admin_conn(build_conn()), path)
    assert redirected_to(revoked) == ~p"/users/#{user}/edit"
    assert redirected_to(get(session, ~p"/users")) == ~p"/users/log_in"
    refute Users.get_user_by_session_token(second_token)
    assert :error = Users.verify_sign_in_code(user.email, "browser", code)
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
