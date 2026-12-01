defmodule SeatyReservationWeb.AllocationComponents do
  use Phoenix.Component

  import SeatyReservationWeb.CoreComponents, only: [table: 1]

  alias SeatyReservation.Room

  @reservation_colors [
    "bg-red-100",
    "bg-blue-100",
    "bg-green-100",
    "bg-yellow-100",
    "bg-purple-100",
    "bg-pink-100",
    "bg-indigo-100",
    "bg-teal-100",
    "bg-orange-100",
    "bg-cyan-100",
    "bg-rose-100",
    "bg-emerald-100"
  ]

  def color_for_reservation(reservation) when is_map(reservation) do
    if reservation[:group] do
      color_for_reservation(reservation[:group])
    else
      color_for_reservation(reservation[:code] || reservation["code"])
    end
  end

  def color_for_reservation(group_or_code),
    do: Enum.at(@reservation_colors, rem(abs(:erlang.crc32(to_string(group_or_code))), 12))

  @doc """
  Renders a row of seats for the allocation visualization.

  ## Attributes

  * row_number - The row number to display
  * seat_count - Number of seats in this row
  * assigned - List of assigned seats for this row (maps with :row, :seat, :code, :name)
  """
  def row(assigns) do
    {balcony_section, _} = List.last(Room.sections())
    assigns = assign(assigns, :balcony?, Room.section(assigns.row_number) == balcony_section)

    ~H"""
    <div class="min-w-0 overflow-hidden rounded-lg border border-border bg-surface">
      <div class="px-2 py-3">
        <div class="flex items-center justify-center text-center font-semibold text-text">
          <span><span :if={@balcony?} class="sr-only">Balcony </span>Row <%= @row_number %></span>
          <.row_indicator rows={[@row_number]} class="w-20 h-10" />
        </div>
      </div>
      <div class="p-1">
        <div class="grid grid-cols-2 gap-1">
          <!-- Left column: odd seats -->
          <div class="grid grid-cols-1 gap-1">
            <%= for seat <- 1..@seat_count do %>
              <%= if rem(seat, 2) == 1 do %>
                <% assigned = Enum.find(@assigned, &(&1.seat == seat)) %>
                <.seat_card seat={seat} assigned={assigned} />
              <% end %>
            <% end %>
          </div>
          <!-- Right column: even seats -->
          <div class="grid grid-cols-1 gap-1">
            <%= for seat <- 1..@seat_count do %>
              <%= if rem(seat, 2) == 0 do %>
                <% assigned = Enum.find(@assigned, &(&1.seat == seat)) %>
                <.seat_card seat={seat} assigned={assigned} />
              <% end %>
            <% end %>
            <!-- in case of uneven seats, create a dummy seat so that  the two columns are equally long -->
            <div class="invisible">
              <%= if rem(@seat_count, 2) != 0 do %>
                <.seat_card seat={@seat_count + 1} assigned={nil} />
              <% end %>
            </div>
          </div>
        </div>
      </div>
    </div>
    """
  end

  @doc """
  Renders a seat card for the allocation visualization.

  ## Attributes

  * seat - The seat number
  * assigned - The assigned reservation for this seat (map with :code, :name) or nil
  """
  def seat_card(assigns) do
    ~H"""
    <% bg_class =
      if @assigned do
        color_for_reservation(@assigned)
      else
        "bg-surface-muted"
      end

    text_align_class = if rem(@seat, 2) == 0, do: "text-left", else: "text-right" %>
    <div class={["min-h-[6rem] rounded-md border border-border px-1 py-1.5 [overflow-wrap:anywhere]", bg_class, text_align_class]}>
      <div class="text-xs font-semibold tabular-nums text-text-secondary">
        <%= @seat %>
      </div>
      <%= if @assigned do %>
        <div class="text-xs font-semibold text-text-secondary">
          <%= @assigned.code %>
        </div>
        <div :if={@assigned[:group]} class="text-xs text-text-secondary">
          Group <%= @assigned.group %>
        </div>
        <div class="line-clamp-2 text-xs text-text" title={@assigned.name}>
          <%= @assigned.name %>
        </div>
      <% end %>
    </div>
    """
  end

  attr :rows, :list, required: true
  attr :class, :string, required: true

  def row_indicator(assigns) do
    [{_, front}, {_, rear}, {_, balcony}] = Room.sections()
    assigns =
      assign(assigns,
        front: Enum.map(front, &elem(&1, 0)),
        rear: Enum.map(rear, &elem(&1, 0)),
        balcony: Enum.map(balcony, &elem(&1, 0))
      )

    ~H"""
    <span class="inline-flex max-w-full flex-wrap justify-end" aria-hidden="true">
      <svg
        :if={Enum.any?(@rows, &(&1 in @front or &1 in @rear))}
        class={@class}
        viewBox="0 0 20 10"
      >
        <rect
          :for={{row, index} <- Enum.with_index(@front)}
          data-row={row}
          x={6 + 2 * index}
          y="1"
          width="1"
          height="3"
          class={row_fill(row, @rows)}
        />
        <rect
          :for={{row, index} <- Enum.with_index(@rear)}
          data-row={row}
          x={5 + 2 * index}
          y="5"
          width="1"
          height="3"
          class={row_fill(row, @rows)}
        />
      </svg>
      <svg :if={Enum.any?(@rows, &(&1 in @balcony))} class={@class} viewBox="0 0 20 10">
        <path d="M3.5 6.5h13M4.5 6.5V8h11V6.5" fill="none" stroke-width="0.55" class="stroke-text-secondary" />
        <rect
          :for={{row, index} <- Enum.with_index(@balcony)}
          data-row={row}
          x={6 + 2 * index}
          y="2"
          width="1"
          height="3"
          class={row_fill(row, @rows)}
        />
      </svg>
    </span>
    """
  end

  @doc """
  Renders a ticket card for printing.

  ## Attributes

  * production_name - Name of the production
  * event_date - Date of the event (naive datetime)
  * code - Reservation code
  * row - Row number
  * seat - Seat number
  """
  def ticket_card(assigns) do
    ~H"""
    <div lang="de" class="ticket-card rounded-lg border border-border bg-surface p-3 [overflow-wrap:anywhere]">
      <div class="flex flex-col items-center gap-2">
        <img src="/images/logo_icon.svg" alt="Südtiroler Volksbühne" class="h-12 object-contain brightness-0" />
        <div class="text-center">
          <div class="text-lg font-bold text-text"><%= @production_name %></div>
          <div class="mt-1 text-base text-text-secondary">
            <%= format_date(@event_date) %> | <%= format_time(@event_date) %>
          </div>
          <div class="mt-2">
            <div class="text-base font-medium text-text-secondary">
              <%= @code %>
            </div>
            <div class="text-base text-text-secondary">
              Reihe <%= @row %> | Platz <%= @seat %>
            </div>
          </div>
        </div>
      </div>
    </div>
    """
  end

  def reservation_card(assigns) do
    ~H"""
    <div lang="de" class="reservation-card flex flex-col gap-1 rounded-lg border border-border bg-surface p-5 text-left leading-tight [overflow-wrap:anywhere]">
      <div class="flex flex-wrap items-baseline gap-x-2">
        <span class="text-2xl font-bold text-text"><%= @reservation.code %></span>
        <span class="text-xl font-semibold text-text-secondary"><%= @reservation.seats %> Karten</span>
      </div>
      <div class="text-xl text-text-secondary"><%= @reservation.name %></div>
      <div class="text-lg text-text-secondary"><%= @reservation.internal_comment %></div>
    </div>
    """
  end

  defp row_fill(row, selected_rows) do
    if row in selected_rows, do: "fill-interactive", else: "fill-border"
  end

  @weekday_abbrs ["MO", "DI", "MI", "DO", "FR", "SA", "SO"]

  defp format_date(%NaiveDateTime{year: year, month: month, day: day}) do
    dt = Date.new!(year, month, day)
    wday = Date.day_of_week(dt) - 1
    "#{Enum.at(@weekday_abbrs, wday)} | #{pad(day)}.#{pad(month)}.#{year}"
  end
  defp format_date(_), do: ""

  defp format_time(%NaiveDateTime{hour: hour, minute: minute}), do: "#{pad(hour)}:#{pad(minute)}"
  defp format_time(_), do: ""

  defp pad(n), do: String.pad_leading(to_string(n), 2, "0")

  @doc """
  Renders a reservations table for the allocation details page.

  ## Attributes

  * assigned - List of assigned seats (maps with :code, :name, :seats, :row, :seat)
  """
  def reservations_table(assigns) do
    rows =
      assigns.assigned
      |> Enum.group_by(&{&1.name, &1.code})
      |> Enum.flat_map(fn {{name, code}, entries} ->
        name = name || "—"
        parts = String.split(name) |> Enum.filter(&(String.length(&1) > 3))
        count = length(entries)
        Enum.map([name | parts], &{&1, name, code, count})
      end)
      |> Enum.sort_by(fn {name, _, _, _} -> String.downcase(name) end)

    assigns = assign(assigns, :rows, rows)

    ~H"""
    <.table id="allocation-reservations" label="Allocated reservations" rows={@rows}>
      <:col :let={{name, _, _, _}} label="Name"><%= name %></:col>
      <:col :let={{_, name, _, _}} label="Reservation name"><%= name %></:col>
      <:col :let={{_, _, code, _}} label="Reservation code"><%= code %></:col>
      <:col :let={{_, _, _, count}} label="Seats" numeric><%= count %></:col>
      <:empty>No allocated reservations.</:empty>
    </.table>
    """
  end
end
