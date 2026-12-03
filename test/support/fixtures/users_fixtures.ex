defmodule SeatyReservation.UsersFixtures do
  @moduledoc """
  This module defines test helpers for creating
  entities via the `SeatyReservation.Users` context.
  """

  def unique_user_email, do: "user#{System.unique_integer()}@example.com"
  def user_fixture(attrs \\ %{}) do
    attrs = Map.new(attrs)
    {:ok, user} = SeatyReservation.Users.create_user(Map.put_new(attrs, :email, unique_user_email()))
    user
  end

  def receive_sign_in_code do
    receive do
      {:email, %{subject: "Your SeatyReservation sign-in code", text_body: body}} ->
        [code] = Regex.run(~r/Your sign-in code is: ([0-9]{6})/, body, capture: :all_but_first)
        code
    after
      1_000 -> raise "No sign-in code email received"
    end
  end
end
