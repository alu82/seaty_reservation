defmodule SeatyReservationWeb.UserControllerTest do
  use SeatyReservationWeb.ConnCase

  import SeatyReservation.UsersFixtures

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

      assert html_response(conn, 200) =~ "Edit user"
    end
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
