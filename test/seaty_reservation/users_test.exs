defmodule SeatyReservation.UsersTest do
  use SeatyReservation.DataCase

  import SeatyReservation.UsersFixtures
  alias SeatyReservation.Users
  alias SeatyReservation.Users.SignInCode

  test "bootstraps only one admin and refuses to promote an existing account" do
    existing = user_fixture(%{role: :editor})
    assert {:error, changeset} = Users.bootstrap_admin(existing.email)
    assert errors_on(changeset).email == ["has already been taken"]

    results =
      ["first@example.com", "second@example.com"]
      |> Task.async_stream(&Users.bootstrap_admin/1, max_concurrency: 2)
      |> Enum.map(fn {:ok, result} -> result end)

    assert Enum.count(results, &match?({:ok, %{role: :admin}}, &1)) == 1
    assert {:ok, :already_exists} in results
    assert Users.get_user!(existing.id).role == :editor
  end

  test "expires codes and caps wrong guesses per challenge" do
    user = user_fixture(%{role: :editor})
    assert :ok = Users.request_sign_in_code(user.email, "first")
    expired = receive_sign_in_code()

    SignInCode.for_user(user.id)
    |> Repo.update_all(set: [inserted_at: NaiveDateTime.add(NaiveDateTime.utc_now(:second), -601)])

    assert :error = Users.verify_sign_in_code(user.email, "first", expired)
    assert :ok = Users.request_sign_in_code(user.email, "second")
    code = receive_sign_in_code()
    wrong = if code == "000000", do: "000001", else: "000000"

    for _ <- 1..5, do: assert(:error == Users.verify_sign_in_code(user.email, "second", wrong))
    assert :error = Users.verify_sign_in_code(user.email, "second", code)
  end

  test "throttling counts consumed and superseded codes across browsers" do
    user = user_fixture(%{role: :editor})
    assert :ok = Users.request_sign_in_code(user.email, "first")
    first = receive_sign_in_code()
    assert {:ok, _} = Users.verify_sign_in_code(user.email, "first", first)

    assert :ok = Users.request_sign_in_code(user.email, "second")
    _superseded = receive_sign_in_code()
    assert :ok = Users.request_sign_in_code(user.email, "second")
    current = receive_sign_in_code()

    assert Repo.aggregate(SignInCode.active(SignInCode.for_user(user.id)), :count) == 1
    assert :ok = Users.request_sign_in_code(user.email, "third")
    refute_receive {:email, _}
    assert :error = Users.verify_sign_in_code(user.email, "third", current)
    assert {:ok, _} = Users.verify_sign_in_code(user.email, "second", current)
  end

  test "only one concurrent redemption issues a session" do
    user = user_fixture(%{role: :editor})
    Users.request_sign_in_code(user.email, "browser")
    code = receive_sign_in_code()

    results =
      [code, code]
      |> Task.async_stream(&Users.verify_sign_in_code(user.email, "browser", &1), max_concurrency: 2)
      |> Enum.map(fn {:ok, result} -> result end)

    assert Enum.count(results, &match?({:ok, _}, &1)) == 1
    assert :error in results
  end
end
