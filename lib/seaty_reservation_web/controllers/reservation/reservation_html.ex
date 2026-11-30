defmodule SeatyReservationWeb.ReservationHTML do
  use SeatyReservationWeb, :html
  import SeatyReservationWeb.Commons

  alias SeatyReservation.Authorization
  alias SeatyReservation.Reservations.{Reservation, ReservationGroup}

  defp can_create_group?(user), do: Authorization.can(user.role) |> Authorization.create?(ReservationGroup)

  defp can_edit_reservation?(user), do: Authorization.can(user.role) |> Authorization.update?(Reservation)

  defp reservation_filter_path(event, search, todo_only) do
    ~p"/reservations?#{reservation_filter_params(event, search, todo_only)}"
  end

  defp reservation_filter_params(event, search, todo_only) do
    params = if event, do: %{event_id: event.id}, else: %{}
    params = if search == "", do: params, else: Map.put(params, :q, search)
    if todo_only, do: Map.put(params, :todo, "1"), else: params
  end

  defp follow_up_action(:untracked), do: {"Flag", "open"}
  defp follow_up_action(:open), do: {"Mark done", "done"}
  defp follow_up_action(:done), do: {"Reopen", "open"}

  defp field_text(value) when value in [nil, ""], do: "—"
  defp field_text(value), do: value

  defp reservation_control_class(active) do
    [
      "inline-flex min-h-10 items-center rounded-lg border px-3 py-1.5 text-sm font-semibold leading-6 focus-visible:outline focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-zinc-900",
      if(active,
        do: "border-zinc-900 bg-zinc-900 text-white hover:bg-zinc-700",
        else: "border-zinc-300 bg-white text-zinc-700 hover:bg-zinc-100"
      )
    ]
  end

  attr :label, :string, required: true
  slot :inner_block, required: true

  defp reservation_field(assigns) do
    ~H"""
    <div class="min-w-0">
      <dt class="mb-1 text-xs font-medium text-zinc-600"><%= @label %></dt>
      <dd class="[overflow-wrap:anywhere]"><%= render_slot(@inner_block) %></dd>
    </div>
    """
  end

  embed_templates "reservation_html/*"

  @doc """
  Renders a simple reservation form.
  """
  attr :changeset, Ecto.Changeset, required: true
  attr :events, :list, default: []
  attr :action, :string, required: true

  def reservation_form(assigns)

  defp public_event_options(events) do
    Enum.map(events, fn event ->
      availability =
        if event.active && event.waitlist_enabled && event.seats <= 0 &&
             SeatyReservation.Reservations.waitlist_signup_open?(event.datetime) do
          gettext("Waitlist")
        else
          "#{event.seats} #{gettext("Plätze verfügbar")}"
        end

      {"#{format_datetime(event.datetime)} (#{availability})", event.id}
    end)
  end

  @doc """
  Renders a full reservation form.
  """
  attr :changeset, Ecto.Changeset, required: true
  attr :events, :list, default: []
  attr :action, :string, required: true

  def reservation_form_full(assigns)
end
