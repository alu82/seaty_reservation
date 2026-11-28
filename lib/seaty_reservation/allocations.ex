defmodule SeatyReservation.Allocations do
  @moduledoc """
  The Allocations context.

  Handles seat allocation for reservations in an event.
  Allocations are persisted to the database.
  """

  alias SeatyReservation.Reservations
  alias SeatyReservation.Repo
  alias SeatyReservation.Allocations.Allocation
  alias SeatyReservation.Room

  import Bitwise, only: [band: 2, bsl: 2]
  require Logger

  @default_distance_range 8
  @default_search_budget 10_000
  @search_budgets [@default_search_budget, 25_000, 50_000]
  @distance_ranges [6, @default_distance_range, 10, 12, 14, 16, 18]
  @single_change_budget 2_500
  import Ecto.Query, warn: false

  @doc """
  Allocates seats for all reservations of a specific event.

  Returns a map with:
    - :assigned - list of %{row: integer, seat: integer, code: string, group: integer}
    - :unallocated - list of %{code: string, group: integer, seats: integer}
  """
  def allocate_event(event_id, distance_range \\ @default_distance_range) do
    event_id_int = if is_binary(event_id), do: String.to_integer(event_id), else: event_id
    reservations = Reservations.get_reservations_by_event(event_id_int)
    {result, _summary} =
      allocation_run(reservations, distance_range, @default_search_budget, event_id_int)

    result
  end

  defp allocation_run(reservations, distance_range, search_budget, event_id) do
    active_reservations = Enum.filter(reservations, &(&1.seats > 0))
    code_to_group = Map.new(active_reservations, &{&1.code, &1.group})
    location = build_location()

    groups =
      active_reservations
      |> group_reservations_by_priority()
      |> Enum.reverse()
      |> Enum.with_index()
      |> Enum.map(fn {codes, index} ->
        %{
          codes: codes,
          size: length(codes),
          row_wishes: get_row_wishes(active_reservations, MapSet.new(codes)),
          # Each group's weight exceeds the sum of all lower-priority weights.
          weight: bsl(1, index)
        }
      end)
      |> Enum.reverse()

    {score, placements} = greedy_allocation(location, groups, distance_range, {0, []})
    context = if event_id, do: " event_id=#{event_id}", else: ""

    {{score, placements}, states_visited, outcome} =
      if score == bsl(1, length(groups)) - 1 do
        Logger.debug(
          "Greedy allocation seated all groups#{context}" <>
            " groups=#{length(groups)} distance_range=#{distance_range}"
        )

        {{score, placements}, 0, "complete"}
      else
        retry_allocation(location, groups, distance_range, {score, placements}, context, search_budget)
      end

    summary = %{
      "distance_range" => distance_range,
      "search_budget" => search_budget,
      "states_visited" => states_visited,
      "unallocated_groups" => length(groups) - length(placements),
      "outcome" => outcome
    }

    {allocation_result(groups, score, placements, code_to_group), summary}
  end

  defp retry_allocation(location, groups, range, {_score, placements} = greedy, context, search_budget) do
    group_count = length(groups)

    Logger.info(
      "Searching alternate placements after greedy allocation left groups unallocated" <>
        "#{context} unallocated_groups=#{group_count - length(placements)}" <>
        " distance_range=#{range} search_budget=#{search_budget}"
    )

    # Try changing one decision first, so a deep branch cannot consume the
    # whole budget before the search revisits an earlier placement.
    {best, remaining} =
      search_allocations(
        location,
        groups,
        range,
        {0, []},
        {greedy, @single_change_budget},
        1,
        @single_change_budget
      )

    budget = search_budget - @single_change_budget + remaining

    {{_score, placements} = best, budget} =
      if length(elem(best, 1)) == group_count do
        {best, budget}
      else
        search_allocations(location, groups, range, {0, []}, {best, budget}, :unlimited, search_budget)
      end

    unallocated_count = group_count - length(placements)
    states_visited = search_budget - budget

    summary =
      "#{context} unallocated_groups=#{unallocated_count} states_visited=#{states_visited}"

    outcome =
      cond do
        unallocated_count == 0 ->
          Logger.info("Allocation search seated all groups" <> summary)
          "complete"

        budget == 0 ->
          Logger.warning("Allocation search budget exhausted" <> summary)
          "budget_reached"

        true ->
          Logger.info("Allocation search finished with groups unallocated" <> summary)
          "search_ended"
      end

    {best, states_visited, outcome}
  end

  @doc """
  Groups reservations by priority and group.
  Reservations with group == nil are each in their own group.
  Other reservations are grouped by their group value.
  Groups are ordered by priority (highest first).
  """
  def group_reservations_by_priority(reservations) do
    # Sort all reservations by priority (higher priority first)
    sorted = Enum.sort_by(reservations, fn r -> {-r.prio, r.code} end)

    # Group them, with nil groups being individual
    # Use a manual grouping to preserve priority order
    Enum.reduce(sorted, {[], nil, []}, fn res, {groups_acc, current_group, current_group_seats} ->
      if res.group == nil || res.group != current_group do
        # Start new group
        new_groups =
          if current_group_seats != [], do: groups_acc ++ [current_group_seats], else: groups_acc

        new_current_group_seats = [res]
        {new_groups, res.group, new_current_group_seats}
      else
        # Add to current group
        {groups_acc, current_group, current_group_seats ++ [res]}
      end
    end)
    |> then(fn {groups_acc, _current_group, current_group_seats} ->
      # Add the last accumulated group
      if current_group_seats != [], do: groups_acc ++ [current_group_seats], else: groups_acc
    end)
    |> Enum.map(fn res_list ->
      # Convert reservation list to seat list (duplicate codes by seat count)
      Enum.flat_map(res_list, &List.duplicate(&1.code, &1.seats))
    end)
  end

  defp greedy_allocation(location, pending, distance_range, {score, placements} = result) do
    case next_group(location, free_runs(location), pending, distance_range, :first_per_row) do
      nil ->
        result

      {group, [option | _]} ->
        greedy_allocation(
          place_group(location, group, option),
          List.delete(pending, group),
          distance_range,
          {score + group.weight, [{group, option} | placements]}
        )
    end
  end

  defp search_allocations(_location, _pending, _range, _candidate, {_, 0} = search, _changes, _state_limit),
    do: search

  defp search_allocations(
         location,
         pending,
         range,
         {score, placements} = candidate,
         {{best_score, _} = best, budget},
         changes,
         state_limit
       ) do
    best = if score > best_score, do: candidate, else: best
    runs = free_runs(location)

    # A contiguous run can only shrink as more groups are placed.
    pending = Enum.filter(pending, &fits_in_free_run?(&1, runs))
    upper_score = Enum.reduce(pending, score, &(&1.weight + &2))

    search = {best, budget - 1}

    if upper_score <= elem(best, 0) do
      search
    else
      case next_search_group(location, runs, pending, range, changes) do
        nil ->
          search

        {group, options} ->
          remaining = List.delete(pending, group)

          search =
            options
            |> Enum.with_index(1)
            |> Enum.reduce_while(search, fn {option, index}, {{best_score, _}, budget} = search ->
              if budget == 0 or best_score >= upper_score do
                {:halt, search}
              else
                if index > 1 do
                  {row, start, _last, distance} = option

                  Logger.debug(
                    "Trying alternate allocation placement option=#{index} group_size=#{group.size}" <>
                      " reservation_codes=#{inspect(Enum.uniq(group.codes))}" <>
                      " row=#{row + 1} start_seat=#{start + 1} distance=#{distance}" <>
                      " states_visited=#{state_limit - budget}"
                  )
                end

                assignment = {score + group.weight, [{group, option} | placements]}
                {:cont,
                 search_allocations(
                   place_group(location, group, option),
                   remaining,
                   range,
                   assignment,
                   search,
                   if(index == 1, do: changes, else: use_change(changes)),
                   state_limit
                 )}
              end
            end)

          # Leaving this group out can make room for a higher-priority group
          # that currently has no legal placement.
          {{best_score, _}, _} = search

          if changes != 0 and upper_score - group.weight > best_score do
            search_allocations(
              location,
              remaining,
              range,
              candidate,
              search,
              use_change(changes),
              state_limit
            )
          else
            search
          end
      end
    end
  end

  defp use_change(:unlimited), do: :unlimited
  defp use_change(changes), do: changes - 1

  defp next_search_group(location, runs, pending, range, :unlimited) do
    next_group(location, runs, pending, range, :all)
  end

  defp next_search_group(location, runs, pending, range, changes) do
    case next_group(location, runs, pending, range, :first_per_row) do
      {group, [first | _]} when changes > 0 ->
        {^group, options} = next_group(location, runs, [group], range, :all)
        {group, [first | List.delete(options, first)]}

      {group, [first | _]} ->
        {group, [first]}

      nil ->
        nil
    end
  end

  defp allocation_result(groups, score, placements, code_to_group) do
    assigned =
      placements
      |> Enum.flat_map(fn {group, {row, start, _last, _distance}} ->
        group.codes
        |> Enum.with_index(start)
        |> Enum.map(fn {code, seat} ->
          %{row: row + 1, seat: seat + 1, code: code, group: code_to_group[code]}
        end)
      end)
      |> Enum.sort_by(&{&1.row, &1.seat})

    unallocated =
      groups
      |> Enum.reject(&(band(score, &1.weight) != 0))
      |> Enum.flat_map(fn group ->
        group.codes
        |> Enum.chunk_by(& &1)
        |> Enum.map(fn [code | _] = codes ->
          %{code: code, group: code_to_group[code], seats: length(codes)}
        end)
      end)

    %{assigned: assigned, unallocated: unallocated}
  end

  def build_location do
    # 0-indexed flat list of rows, one entry per row with nil placeholders per seat.
    # Layout (seat counts per row) comes from SeatyReservation.Room.
    Room.seat_counts()
    |> Enum.map(fn seat_count -> List.duplicate(nil, seat_count) end)
  end

  defp get_row_wishes(reservations, reservation_codes) do
    reservations
    |> Enum.filter(fn r ->
      Enum.member?(reservation_codes, r.code) && r.preferred_row && r.preferred_row != ""
    end)
    |> Enum.flat_map(fn r ->
      String.split(r.preferred_row, ",")
      |> Enum.map(fn part ->
        case Integer.parse(String.trim(part)) do
          {num, _} -> num
          :error -> nil
        end
      end)
      |> Enum.reject(&(&1 == nil))
    end)
    |> Enum.uniq()
  end

  defp free_runs(location) do
    location
    |> Enum.with_index()
    |> Enum.map(fn {row, row_nr} ->
      runs =
        row
        |> Enum.with_index()
        |> Enum.chunk_by(fn {seat, _index} -> is_nil(seat) end)
        |> Enum.flat_map(fn
          [{nil, start} | _] = run -> [{start, length(run)}]
          _occupied -> []
        end)

      {row_nr, runs}
    end)
  end

  defp fits_in_free_run?(group, runs) do
    Enum.any?(runs, fn {row, row_runs} ->
      (group.row_wishes == [] or row + 1 in group.row_wishes) and
        Enum.any?(row_runs, fn {_start, size} -> size >= group.size end)
    end)
  end

  defp next_group(location, runs, pending, distance_range, mode) do
    Enum.find_value(pending, fn group ->
      options =
        runs
        |> Enum.flat_map(fn {row, row_runs} ->
          row_runs
          |> candidate_starts(group.size, mode)
          |> Enum.map(fn start ->
            last = start + group.size - 1
            {row, start, last, get_distance(row, last)}
          end)
        end)
        |> find_options(group.row_wishes, distance_range)
        |> then(&validate_options(location, &1))
        |> Enum.sort_by(fn {row, start, _last, distance} -> {distance, row, start} end)

      if options != [], do: {group, options}
    end)
  end

  defp candidate_starts(runs, size, :first_per_row) do
    case Enum.find(runs, fn {_start, length} -> length >= size end) do
      nil -> []
      {start, _length} -> [start]
    end
  end

  defp candidate_starts(runs, size, :all) do
    for {start, length} <- runs, length >= size, seat <- start..(start + length - size), do: seat
  end

  defp place_group(location, group, {row, start, _last, _distance}) do
    List.update_at(location, row, fn seats ->
      {before, rest} = Enum.split(seats, start)
      before ++ group.codes ++ Enum.drop(rest, group.size)
    end)
  end

  defp find_options(options, row_wishes, distance_range) do
    case options do
      [] ->
        []

      _ ->
        if row_wishes != [] do
          # Filter by row wishes (note: row_wishes are 1-indexed, row_nr is 0-indexed)
          Enum.filter(options, fn {row_nr, _, _, _} -> Enum.member?(row_wishes, row_nr + 1) end)
        else
          min_distance = Enum.min_by(options, &elem(&1, 3)) |> elem(3)

          Enum.filter(options, fn {_, _, _, distance} ->
            distance <= min_distance + distance_range
          end)
        end
    end
  end

  @doc """
  Validates allocation options based on various constraints.
  """
  def validate_options(location, options) do
    Enum.filter(options, fn option ->
      {row_nr, seat_nr, last_nr, _} = option
      row = Enum.at(location, row_nr)
      number_of_seats = last_nr - seat_nr + 1
      free_in_row = length(Enum.filter(row, &(&1 == nil)))

      # Match Python behavior: condition 3 (all seats in row are free) overrides all
      if number_of_seats == free_in_row do
        true
      else
        cond do
          row_nr <= Room.first_section_last_index() and number_of_seats == free_in_row - 1 -> false
          rem(number_of_seats, 2) == 0 && rem(seat_nr, 2) == 1 -> false
          true -> true
        end
      end
    end)
  end

  # Base distance comes from the Room row layout (category-based, see Room).
  # row_nr is 0-indexed (location index); Room.base_distance is 1-indexed.
  defp get_distance(row_nr, seat_nr) do
    Room.base_distance(row_nr + 1) + seat_nr
  end

  @doc """
  Creates an allocation for the given reservations.
  """
  def create_allocation(reservations) when is_list(reservations) do
    {result, _summary} =
      allocation_run(reservations, @default_distance_range, @default_search_budget, nil)

    result
  end

  def create_allocation(attrs) when is_map(attrs) do
    Map.keys(attrs)
  end

  @doc """
  Persists an allocation for the given event.
  Computes the allocation and saves it to the database.
  """
  def persist_allocation(event_id, distance_range \\ @default_distance_range) do
    save_allocation(event_id, distance_range, @default_search_budget)
  end

  @doc "Returns the options and defaults for the staff allocation form."
  def search_settings do
    %{
      distance_ranges: @distance_ranges,
      search_budgets: @search_budgets,
      default_distance_range: @default_distance_range,
      default_search_budget: @default_search_budget
    }
  end

  @doc "Validates staff form settings before computing and saving an allocation."
  def persist_allocation_with_settings(event_id, params) do
    range_param = Map.get(params, "distance_range", Integer.to_string(@default_distance_range))
    budget_param = Map.get(params, "search_budget", Integer.to_string(@default_search_budget))

    with range when is_integer(range) <- Enum.find(@distance_ranges, &(to_string(&1) == range_param)),
         budget when is_integer(budget) <- Enum.find(@search_budgets, &(to_string(&1) == budget_param)) do
      save_allocation(event_id, range, budget)
    else
      nil -> {:error, :invalid_settings}
    end
  end

  defp save_allocation(event_id, distance_range, search_budget) do
    event_id_int = if is_binary(event_id), do: String.to_integer(event_id), else: event_id
    reservations = Reservations.get_reservations_by_event(event_id_int)
    {result, summary} = allocation_run(reservations, distance_range, search_budget, event_id_int)

    %Allocation{event_id: event_id_int, result: Map.put(result, "search", summary)}
    |> Allocation.changeset(%{})
    |> Repo.insert()
  end

  @doc """
  Returns the list of allocations for an event.
  """
  def list_allocations_by_event(event_id) do
    event_id_int = if is_binary(event_id), do: String.to_integer(event_id), else: event_id

    Repo.all(
      from a in Allocation, where: a.event_id == ^event_id_int, order_by: [desc: a.inserted_at]
    )
  end

  @doc """
  Gets a single allocation.
  Raises `Ecto.NoResultsError` if the Allocation does not exist.
  """
  def get_allocation!(id) do
    Repo.get!(Allocation, id)
  end

  @doc """
  Deletes an allocation.
  """
  def delete_allocation(%Allocation{} = allocation) do
    Repo.delete(allocation)
  end

  @doc """
  Returns whether an allocation is up to date.
  An allocation is up to date if its created timestamp is greater than
  the max updated_at timestamp of the reservations belonging to its event.
  """
  def is_up_to_date(%Allocation{} = allocation) do
    query =
      from r in SeatyReservation.Reservations.Reservation,
        where: r.event_id == ^allocation.event_id,
        select: max(r.updated_at)

    case Repo.one(query) do
      nil -> true
      max_updated_at -> NaiveDateTime.compare(allocation.inserted_at, max_updated_at) in [:eq, :gt]
    end
  end

  @doc """
  Returns whether an allocation is fully allocated (no unallocated reservations).
  """
  def fully_allocated?(%Allocation{} = allocation) do
    result = allocation.result
    length(result["unallocated"]) == 0
  end
end
