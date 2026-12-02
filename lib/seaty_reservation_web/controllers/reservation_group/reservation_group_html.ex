defmodule SeatyReservationWeb.ReservationGroupHTML do
  use SeatyReservationWeb, :html

  import SeatyReservationWeb.Commons, only: [format_datetime: 1]

  alias SeatyReservation.Authorization
  alias SeatyReservation.Reservations.ReservationGroup

  attr :id, :string, required: true
  attr :label, :string, required: true
  attr :reservations, :list, required: true
  attr :selected, :list, default: []
  attr :editable, :boolean, default: false

  defp bookings_table(assigns) do
    ~H"""
    <.table scroll id={@id} label={@label} rows={@reservations}>
      <:col :if={@editable} :let={reservation} label="In group">
        <label class="inline-flex cursor-pointer items-center justify-center [@media(pointer:coarse)]:min-h-control-touch [@media(pointer:coarse)]:w-11">
          <input
            type="checkbox"
            class={checkbox_classes()}
            name="members[]"
            value={reservation.id}
            checked={to_string(reservation.id) in @selected}
          />
          <span class="sr-only">Include <%= reservation.code %> in the group</span>
        </label>
      </:col>
      <:col :let={reservation} label="Reservation code"><span data-reservation-search-field><%= reservation.code %></span></:col>
      <:col :let={reservation} label="Name"><span data-reservation-search-field><%= reservation.name %></span></:col>
      <:col :let={reservation} label="Comment">
        <div data-reservation-search-field class="min-w-[6rem] max-w-xs whitespace-pre-line [overflow-wrap:anywhere]"><%= reservation.comment %></div>
      </:col>
      <:col :let={reservation} label="Seats" numeric><%= reservation.seats %></:col>
      <:col :let={reservation} label="Priority" numeric><%= reservation.prio %></:col>
      <:empty>No reservations in this list.</:empty>
    </.table>
    """
  end

  embed_templates "reservation_group_html/*"
end
