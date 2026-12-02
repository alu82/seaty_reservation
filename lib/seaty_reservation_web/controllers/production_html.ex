defmodule SeatyReservationWeb.ProductionHTML do
  use SeatyReservationWeb, :html

  alias SeatyReservation.Authorization
  alias SeatyReservation.Productions.Production

  embed_templates "production_html/*"

  defp decimal(value), do: :erlang.float_to_binary(value * 1.0, decimals: 1)

  defp chart_tick_indices(count, limit) do
    for index <- 0..(min(count, limit) - 1) do
      round(index * (count - 1) / max(min(count, limit) - 1, 1))
    end
  end

  attr :activity, :list, required: true
  attr :mode, :atom, required: true
  attr :capacity, :integer, required: true

  defp activity_chart(assigns) do
    maximum =
      if assigns.mode == :cumulative do
        assigns.capacity
      else
        assigns.activity |> Enum.map(& &1.weekly) |> Enum.max() |> max(1)
      end
    count = length(assigns.activity)
    points = assigns.activity |> Enum.with_index() |> Enum.map(fn {point, index} ->
      value = Map.fetch!(point, assigns.mode)
      Map.merge(point, %{x: (index + 0.5) * 800 / count, y: 180 - value / max(maximum, 1) * 180, value: value})
    end)

    mobile_ticks = chart_tick_indices(count, 3)
    ticks = points |> Enum.with_index() |> Enum.map(fn {point, index} ->
      Map.put(point, :mobile, index in mobile_ticks)
    end)

    assigns = assign(assigns,
      points: points,
      maximum: maximum,
      bar_width: 640 / count,
      line: "0,180 " <> Enum.map_join(points, " ", &"#{&1.x},#{&1.y}") <> " 800,#{List.last(points).y}",
      ticks: ticks
    )

    ~H"""
    <figure aria-label={if @mode == :weekly, do: "Weekly currently reserved seats", else: "Cumulative currently reserved seats"}>
      <div class="flex gap-2">
        <div aria-hidden="true" class="flex w-12 shrink-0 flex-col justify-between text-right text-xs tabular-nums text-text-muted">
          <span><%= @maximum %></span><span><%= decimal(@maximum / 2) %></span><span>0</span>
        </div>
        <svg viewBox="0 0 800 180" preserveAspectRatio="none" class="h-48 min-w-0 flex-1 overflow-visible" role="img" aria-labelledby="activity-svg-title activity-svg-description">
          <title id="activity-svg-title"><%= if @mode == :weekly, do: "Weekly", else: "Cumulative" %> currently reserved seats by creation week</title>
          <desc id="activity-svg-description">Retrospective current seat counts, not historical occupancy. Exact values follow in View weekly values.</desc>
          <line :for={y <- [0, 45, 90, 135, 180]} x1="0" x2="800" y1={y} y2={y} class="stroke-border" vector-effect="non-scaling-stroke" />
          <%= if @mode == :cumulative do %>
            <polygon points={"0,180 #{@line} 800,180"} class="fill-selected" />
            <polyline points={@line} fill="none" class="stroke-interactive" stroke-width="2" vector-effect="non-scaling-stroke" />
          <% else %>
            <rect :for={point <- @points} x={point.x - @bar_width / 2} y={point.y} width={@bar_width} height={180 - point.y} class="fill-interactive">
              <title>Week of <%= point.week %>: <%= point.value %> currently reserved seats</title>
            </rect>
          <% end %>
        </svg>
      </div>
      <div aria-hidden="true" class="relative ml-14 mt-2 h-10 text-xs tabular-nums text-text-muted">
        <span
          :for={tick <- @ticks}
          class={["absolute -translate-x-1/2 flex-col text-center", if(tick.mobile, do: "flex", else: "hidden sm:flex")]}
          style={"left: clamp(2.5rem, #{tick.x / 8}%, calc(100% - 2.5rem))"}
        >
          <span><%= tick.week %></span>
        </span>
      </div>
      <details class="mt-4 text-sm">
        <summary class="cursor-pointer text-interactive">View weekly values</summary>
        <div class="mt-2 max-h-64 overflow-auto">
          <.table id="production-weekly-values" label="Currently reserved seats grouped by creation week" rows={@points} scroll>
            <:col :let={point} label="Week of (UTC)" class="whitespace-nowrap tabular-nums"><%= point.week %></:col>
            <:col :let={point} label="Weekly seats" numeric><%= point.weekly %></:col>
            <:col :let={point} label="Cumulative seats" numeric><%= point.cumulative %></:col>
          </.table>
        </div>
      </details>
    </figure>
    """
  end
end
