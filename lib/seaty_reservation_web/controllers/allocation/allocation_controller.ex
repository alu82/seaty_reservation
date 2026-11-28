defmodule SeatyReservationWeb.AllocationController do
  use SeatyReservationWeb, :controller
  alias SeatyReservation.Allocations

  alias SeatyReservationWeb.AllocationHTML

  def create(conn, %{"event_id" => event_id} = params) do
    conn =
      case Allocations.persist_allocation_with_settings(event_id, params) do
        {:ok, allocation} ->
          case AllocationHTML.partial_allocation_message(allocation.result["search"]) do
            nil -> put_flash(conn, :info, "Allocation created successfully.")
            message -> put_flash(conn, :warning, message)
          end

        {:error, :invalid_settings} ->
          put_flash(conn, :error, "Select a valid distance range and search budget.")

        {:error, _changeset} ->
          put_flash(conn, :error, "Failed to create allocation.")
      end

    redirect(conn, to: ~p"/events/#{event_id}")
  end

  def show(conn, %{"event_id" => _event_id, "id" => id}) do
    allocation = Allocations.get_allocation!(id) |> SeatyReservation.Repo.preload([:event, event: :production])
    is_up_to_date = Allocations.is_up_to_date(allocation)
    fully_allocated = Allocations.fully_allocated?(allocation)
    reservations = SeatyReservation.Reservations.get_reservations_by_event(allocation.event_id)
    code_to_name = Map.new(reservations, &{&1.code, &1.name})
    active_reservations = Enum.filter(reservations, &(&1.seats > 0))

    result = allocation.result

    result_with_names = %{
      assigned:
        Enum.map(result["assigned"], fn entry ->
          entry
          |> Map.put(:name, code_to_name[entry["code"]])
          |> Enum.into(%{}, fn {k, v} ->
            key = if is_binary(k), do: String.to_atom(k), else: k
            {key, v}
          end)
        end),
      unallocated:
        Enum.map(result["unallocated"], fn entry ->
          entry
          |> Map.put(:name, code_to_name[entry["code"]])
          |> Enum.into(%{}, fn {k, v} ->
            key = if is_binary(k), do: String.to_atom(k), else: k
            {key, v}
          end)
        end)
    }

    assigned_set = MapSet.new(result_with_names.assigned, &{&1.row, &1.seat})

    unassigned_seats =
      SeatyReservation.Room.row_numbers()
      |> Enum.flat_map(fn row ->
        seat_count = SeatyReservation.Room.seats(row)

        for seat <- 1..seat_count, not MapSet.member?(assigned_set, {row, seat}) do
          %{row: row, seat: seat, code: nil}
        end
      end)

    render(conn, :show,
      allocation: allocation,
      is_up_to_date: is_up_to_date,
      fully_allocated: fully_allocated,
      result: result_with_names,
      unassigned_seats: unassigned_seats,
      production_name: allocation.event.production.name,
      event_date: allocation.event.datetime,
      active_reservations: active_reservations
    )
  end

  def delete(conn, %{"event_id" => event_id, "id" => id}) do
    allocation = Allocations.get_allocation!(id)

    case Allocations.delete_allocation(allocation) do
      {:ok, _} ->
        conn
        |> put_flash(:info, "Allocation deleted successfully.")
        |> redirect(to: ~p"/events/#{event_id}")

      {:error, _} ->
        conn
        |> put_flash(:error, "Failed to delete allocation.")
        |> redirect(to: ~p"/events/#{event_id}")
    end
  end
end
