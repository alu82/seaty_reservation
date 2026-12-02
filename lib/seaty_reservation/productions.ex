defmodule SeatyReservation.Productions do
  @moduledoc """
  The Productions context.
  """

  import Ecto.Query, warn: false
  alias SeatyReservation.Repo

  alias SeatyReservation.Productions.Production
  alias SeatyReservation.Events.Event
  alias SeatyReservation.Reservations.Reservation

  @doc """
  Production-wide current totals and retrospective activity, in Monday-based UTC weeks.

  Activity attributes current seats to creation dates; it is not historical occupancy.
  Event capacities are aggregated separately so reservation joins cannot multiply them.
  """
  def analytics(%Production{id: id}) do
    events = Repo.one(
      from e in Event, where: e.production_id == ^id,
        select: %{event_count: count(e.id), total_capacity: coalesce(sum(e.total_seats), 0)}
    )

    reservations = from r in Reservation,
      join: e in Event, on: r.event_id == e.id,
      where: e.production_id == ^id

    totals = Repo.one(
      from r in reservations,
        select: %{
          reserved_seats: coalesce(sum(r.seats), 0),
          active_count: coalesce(sum(fragment("CASE WHEN ? > 0 THEN 1 ELSE 0 END", r.seats)), 0),
          cancelled_count: coalesce(sum(fragment("CASE WHEN ? = 0 THEN 1 ELSE 0 END", r.seats)), 0),
          undated_seats: coalesce(sum(fragment("CASE WHEN ? IS NULL THEN ? ELSE 0 END", r.inserted_at, r.seats)), 0)
        }
    )

    daily = Repo.all(
      from r in reservations,
        where: r.seats > 0 and not is_nil(r.inserted_at),
        group_by: fragment("date(?)", r.inserted_at),
        order_by: fragment("date(?)", r.inserted_at),
        select: {type(fragment("date(?)", r.inserted_at), :date), sum(r.seats)}
    )

    events
    |> Map.merge(totals)
    |> Map.merge(%{
      occupancy: if(events.total_capacity > 0, do: totals.reserved_seats / events.total_capacity * 100, else: 0.0),
      remaining_capacity: max(events.total_capacity - totals.reserved_seats, 0),
      average_party_size: if(totals.active_count > 0, do: totals.reserved_seats / totals.active_count, else: 0.0),
      activity: weekly_activity(daily)
    })
  end

  defp weekly_activity([]), do: []

  defp weekly_activity(daily) do
    weekly = Enum.reduce(daily, %{}, fn {date, seats}, acc ->
      Map.update(acc, Date.beginning_of_week(date), seats, &(&1 + seats))
    end)
    first = daily |> hd() |> elem(0) |> Date.beginning_of_week()
    last = daily |> List.last() |> elem(0) |> Date.beginning_of_week()

    {points, _} =
      first
      |> Date.range(last, 7)
      |> Enum.map_reduce(0, fn week, cumulative ->
        seats = Map.get(weekly, week, 0)
        {%{week: week, weekly: seats, cumulative: cumulative + seats}, cumulative + seats}
      end)

    points
  end

  @doc """
  Returns the list of productions.

  ## Examples

      iex> list_productions()
      [%Production{}, ...]

  """
  def list_productions do
    Repo.all(Production)
  end

  def list_productions_with_event_counts do
    Repo.all(
      from production in Production,
        left_join: event in assoc(production, :events),
        group_by: production.id,
        select: {production, count(event.id)}
    )
  end

  @doc """
  Gets a single production.

  Raises `Ecto.NoResultsError` if the Production does not exist.

  ## Examples

      iex> get_production!(123)
      %Production{}

      iex> get_production!(456)
      ** (Ecto.NoResultsError)

  """
  def get_production!(id), do: Repo.get!(Production, id)

  def count_reserved_seats(%Production{} = production) do
    events = Ecto.assoc(production, :events)

    Repo.one(
      from event in events,
        join: reservation in assoc(event, :reservations),
        select: coalesce(sum(reservation.seats), 0)
    )
  end

  @doc """
  Creates a production.

  ## Examples

      iex> create_production(%{field: value})
      {:ok, %Production{}}

      iex> create_production(%{field: bad_value})
      {:error, %Ecto.Changeset{}}

  """
  def create_production(attrs) do
    %Production{}
    |> Production.changeset(attrs)
    |> Repo.insert()
  end

  @doc """
  Updates a production.

  ## Examples

      iex> update_production(production, %{field: new_value})
      {:ok, %Production{}}

      iex> update_production(production, %{field: bad_value})
      {:error, %Ecto.Changeset{}}

  """
  def update_production(%Production{} = production, attrs) do
    production
    |> Production.changeset(attrs)
    |> Repo.update()
  end

  @doc """
  Deletes a production.

  ## Examples

      iex> delete_production(production)
      {:ok, %Production{}}

      iex> delete_production(production)
      {:error, %Ecto.Changeset{}}

  """
  def delete_production(%Production{} = production) do
    Repo.delete(production)
  end

  @doc """
  Returns an `%Ecto.Changeset{}` for tracking production changes.

  ## Examples

      iex> change_production(production)
      %Ecto.Changeset{data: %Production{}}

  """
  def change_production(%Production{} = production, attrs \\ %{}) do
    Production.changeset(production, attrs)
  end
end
