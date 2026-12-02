defmodule SeatyReservationWeb.ProductionHTML do
  use SeatyReservationWeb, :html

  alias SeatyReservation.Authorization
  alias SeatyReservation.Productions.Production

  embed_templates "production_html/*"
end
