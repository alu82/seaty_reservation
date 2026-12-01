defmodule SeatyReservationWeb.EventHTML do
  use SeatyReservationWeb, :html
  import SeatyReservationWeb.Commons

  alias SeatyReservation.Authorization
  alias SeatyReservation.Allocations.Allocation
  alias SeatyReservation.Events.Event
  alias SeatyReservation.Reservations.Reservation

  defp can_book_waitlist?(user), do: Authorization.update?(Authorization.can(user.role), Reservation)

  defp can_remove_waitlist?(user), do: Authorization.delete?(Authorization.can(user.role), Reservation)

  defp occupancy_percent(_reserved, total) when total <= 0, do: 0
  defp occupancy_percent(reserved, total), do: min(100, max(0, reserved * 100 / total))

  embed_templates "event_html/*"

  @doc """
  Renders a event form.
  """
  attr :changeset, Ecto.Changeset, required: true
  attr :action, :string, required: true
  attr :productions, :list, default: []

  def event_form(assigns)
end
