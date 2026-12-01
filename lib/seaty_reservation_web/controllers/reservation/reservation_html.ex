defmodule SeatyReservationWeb.ReservationHTML do
  use SeatyReservationWeb, :html
  import SeatyReservationWeb.Commons
  import SeatyReservationWeb.AllocationComponents, only: [row_indicator: 1]

  alias SeatyReservation.Authorization
  alias SeatyReservation.Reservations.{Reservation, ReservationGroup}
  alias SeatyReservation.Room

  defp can_create_group?(user), do: Authorization.can(user.role) |> Authorization.create?(ReservationGroup)

  defp reservation_event_labels(reservations) do
    reservations
    |> Enum.map(& &1.event)
    |> Enum.uniq_by(& &1.id)
    |> event_tab_labels()
    |> Map.new(fn {event, label, subtitle} -> {event.id, {label, subtitle}} end)
  end

  defp event_tab_labels(events) do
    show_productions = length(Enum.uniq_by(events, & &1.production_id)) > 1

    tabs =
      for event <- events do
        label = "#{event.code} · #{format_datetime(event.datetime)}"
        production = if show_productions && event.production, do: event.production.name
        {event, {label, production}}
      end

    counts = Enum.frequencies_by(tabs, &elem(&1, 1))

    for {event, {label, production} = key} <- tabs do
      subtitle =
        if counts[key] > 1 do
          Enum.join(Enum.reject([production, "Event #{event.id}"], &is_nil/1), " · ")
        else
          production
        end

      {event, label, subtitle}
    end
  end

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

  attr :value, :string, required: true

  defp preferred_row_indicator(assigns) do
    valid_rows = Room.rows()
    parsed = assigns.value |> String.split(",") |> Enum.map(&Integer.parse(String.trim(&1)))

    rows =
      if Enum.all?(parsed, fn
           {row, ""} -> Map.has_key?(valid_rows, row)
           _ -> false
         end),
        do: Enum.map(parsed, &elem(&1, 0)),
        else: []

    assigns = assign(assigns, :rows, rows)

    ~H"""
    <span
      :if={@rows != []}
      class="inline-flex min-w-0 items-center"
      role="img"
      aria-label={"Preferred row: #{@value}"}
      title={"Preferred row: #{@value}"}
    >
      <.row_indicator rows={@rows} class="h-6 w-12" />
    </span>
    <div :if={@rows == []} class="max-w-40 text-sm text-text-secondary [overflow-wrap:anywhere]">
      <span class="sr-only">Preferred row: </span><%= @value %>
    </div>
    """
  end

  attr :label, :string, required: true
  slot :inner_block, required: true

  defp reservation_field(assigns) do
    ~H"""
    <div class="min-w-0">
      <dt class="mb-1 text-xs font-medium text-text-muted"><%= @label %></dt>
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
