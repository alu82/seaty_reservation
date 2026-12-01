defmodule SeatyReservationWeb.UserHTML do
  use SeatyReservationWeb, :html

  alias SeatyReservation.Authorization
  alias SeatyReservation.Users.User

  embed_templates "user_html/*"
end
