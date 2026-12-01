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

  defp remaining_capacity(event, reserved_seats) do
    max(0, event.total_seats - Map.get(reserved_seats, event.id, 0))
  end

  attr :event, Event, required: true
  attr :remaining_capacity, :integer, required: true

  defp event_status(assigns) do
    ~H"""
    <div class="max-sm:flex max-sm:flex-wrap max-sm:items-center max-sm:gap-x-2 max-sm:gap-y-1 max-sm:text-compact">
      <span class={["inline-flex items-center gap-1", @event.active && "text-success", !@event.active && "text-text-secondary"]}>
        <.icon name={if @event.active, do: "hero-check-circle", else: "hero-minus-circle"} class="h-4 w-4" />
        <%= if @event.active, do: "Active", else: "Inactive" %>
      </span>
      <p class="text-compact text-text-secondary">
        <span class="mr-1 sm:hidden" aria-hidden="true">·</span>
        <%= if @event.waitlist_enabled, do: "Waiting list enabled", else: "Waiting list disabled" %>
      </p>
      <p :if={@event.total_seats > 0 && @remaining_capacity == 0} class="text-compact font-medium text-warning">
        Sold out
      </p>
    </div>
    """
  end

  embed_templates "event_html/*"

  @doc """
  Renders a event form.
  """
  attr :changeset, Ecto.Changeset, required: true
  attr :action, :string, required: true
  attr :productions, :list, default: []

  def event_form(assigns)
end
