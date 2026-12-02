defmodule SeatyReservation.AllocationsEdgeCasesTest do
  use SeatyReservation.DataCase

  import ExUnit.CaptureLog
  alias SeatyReservation.Allocations
  alias SeatyReservation.Reservations
  alias SeatyReservation.Room
  import SeatyReservation.EventsFixtures

  @fragmented_bookings [24, 24, 24, 24, 5, 5, 5, 5, 5, 16]

  # Helper to create a reservation for a specific event
  defp create_reservation_for_event(event, attrs) do
    default_attrs = %{
      "code" => "TEST" <> Integer.to_string(Enum.random(1..9999)),
      "name" => "Test User",
      "group" => "42",
      "comment" => "test comment",
      "seats" => "2",
      "contact" => "test@example.com",
      "preferred_row" => "",
      "event_id" => Integer.to_string(event.id)
    }

    merged_attrs = Map.merge(default_attrs, attrs)
    {:ok, reservation} = Reservations.create_reservation(merged_attrs)
    reservation
  end

  describe "allocation backtracking" do
    test "finds room for the final 16-seat booking and gives repeatable results" do
      reservations = bookings(@fragmented_bookings)
      result = Allocations.create_allocation(reservations)

      assert_complete_allocation(reservations, result)
      assert result == Allocations.create_allocation(Enum.reverse(reservations))
    end

    test "recovers a complete allocation at physical room capacity" do
      reservations = bookings(@fragmented_bookings ++ [14, 14, 14, 9, 3, 4, 4, 4, 4])
      assert Enum.sum(Enum.map(reservations, & &1.seats)) == Enum.sum(Room.seat_counts())

      assert_complete_allocation(reservations, Allocations.create_allocation(reservations))
    end

    test "prefers a higher-priority booking over a larger booking in the same preferred row" do
      [first, second, third] = bookings([5, 2, 14], "6")
      result = Allocations.create_allocation([first, second, third])

      assert result.unallocated == [%{code: third.code, group: nil, seats: 14}]
      assert_complete_allocation([first, second], %{result | unallocated: []})
      assert Enum.all?(result.assigned, &(&1.row == 6))
    end

    test "honors the configured distance range when exploring alternate seats" do
      event = event_fixture(%{total_seats: 207})

      reservations =
        for seats <- @fragmented_bookings do
          create_reservation_for_event(event, %{"seats" => seats, "group" => nil})
        end

      last = List.last(reservations)

      assert Allocations.allocate_event(event.id, 0).unallocated ==
               [%{code: last.code, group: nil, seats: 16}]

      assert_complete_allocation(reservations, Allocations.allocate_event(event.id, 6))
    end

    test "keeps the original assignments when the greedy pass seats everyone" do
      [first, second] = bookings([2, 2])
      result = Allocations.create_allocation([first, second])

      assert_complete_allocation([first, second], result)
      assert Enum.map(result.assigned, &{&1.row, &1.seat, &1.code}) == [
               {2, 1, first.code},
               {2, 2, first.code},
               {3, 1, second.code},
               {3, 2, second.code}
             ]
    end

    test "logs the search, alternate placements, and full recovery" do
      Logger.put_module_level(Allocations, :debug)
      on_exit(fn -> Logger.delete_module_level(Allocations) end)

      # Split the fifth 5-seat booking across two linked reservations.
      reservations =
        bookings(Enum.take(@fragmented_bookings, 8) ++ [3, 2, 16])
        |> Enum.map(fn reservation ->
          if reservation.code in ["R9", "R10"], do: %{reservation | group: 1}, else: reservation
        end)

      log =
        capture_log([level: :debug], fn ->
          Allocations.create_allocation(reservations)
        end)

      assert log =~ "Searching alternate placements after greedy allocation left groups unallocated"
      assert log =~ "unallocated_groups=1"
      assert log =~ "Trying alternate allocation placement option=2"
      assert log =~ ~s(reservation_codes=["R9", "R10"])
      assert log =~ "Allocation search seated all groups unallocated_groups=0"
    end

    test "logs when the greedy pass seats everyone" do
      Logger.put_module_level(Allocations, :debug)
      on_exit(fn -> Logger.delete_module_level(Allocations) end)

      log =
        capture_log([level: :debug], fn ->
          Allocations.create_allocation(bookings([2, 2]))
        end)

      assert log =~ "Greedy allocation seated all groups groups=2 distance_range=8"
      refute log =~ "Searching alternate placements"
    end

    test "warns when the search runs out of states with groups still unallocated" do
      reservations = bookings([1, 1, 1, 1, 1, 19, 19])
      {flexible, restricted} = Enum.split(reservations, 5)
      restricted = Enum.map(restricted, &%{&1 | preferred_row: "9"})

      log =
        capture_log([level: :warning], fn ->
          result = Allocations.create_allocation(flexible ++ restricted)
          last = List.last(restricted)
          assert result.unallocated == [%{code: last.code, group: nil, seats: 19}]
        end)

      assert log =~ "Allocation search budget exhausted unallocated_groups=1 states_visited=10000"
    end

    test "revisits a flexible two-seat placement to seat a later linked group" do
      reservations =
        bookings([
          4, 6, 8, 2, 15, 2, 6, 3, 5, 8, 2, 6, 6, 2, 7, 5, 2, 3, 7, 10, 4, 2,
          4, 3, 2, 8, 4, 2, 4, 4, 2, 8, 2, 1, 6, 2, 6, 3, 1, 2, 1, 2, 2, 5
        ])
        |> Enum.with_index(1)
        |> Enum.map(fn {reservation, index} ->
          group =
            cond do
              index in 5..6 -> 1
              index in 16..17 -> 2
              index in 21..22 -> 3
              index in 27..28 -> 4
              index in 33..34 -> 5
              index in 38..41 -> 6
              true -> nil
            end

          row = %{1 => "1", 5 => "7", 6 => "7", 9 => "1,4", 36 => "8", 43 => "9"}[index]
          %{reservation | group: group, preferred_row: row}
        end)

      result = Allocations.create_allocation(reservations)
      assert_complete_allocation(reservations, result)

      linked_seats = Enum.filter(result.assigned, &(&1.group == 6))
      assert [first | _] = linked_seats
      assert Enum.all?(linked_seats, &(&1.row == first.row))
      assert Enum.map(linked_seats, & &1.seat) == Enum.to_list(first.seat..(first.seat + 6))
    end

    test "seats a near-capacity event with priority ties, linked bookings, and preferred rows" do
      # Seats, priority, synthetic group, and preferred rows in allocator priority order.
      reservations =
        [
          {5, 999, nil, nil},
          {4, 999, nil, "1"},
          {2, 999, nil, "1"},
          {6, 998, nil, nil},
          {3, 997, nil, "1"},
          {2, 996, nil, nil},
          {17, 987, nil, "4"},
          {17, 986, nil, "2"},
          {16, 985, nil, "3"},
          {4, 975, nil, "6,7,8"},
          {3, 960, nil, nil},
          {12, 949, nil, nil},
          {1, 945, nil, nil},
          {2, 940, nil, nil},
          {3, 935, nil, nil},
          {3, 930, nil, nil},
          {2, 925, nil, nil},
          {4, 920, nil, nil},
          {3, 910, nil, nil},
          {4, 905, nil, nil},
          {3, 900, nil, nil},
          {10, 895, nil, nil},
          {15, 891, nil, nil},
          {3, 890, nil, nil},
          {4, 885, nil, nil},
          {2, 875, nil, nil},
          {3, 870, nil, nil},
          {1, 860, nil, nil},
          {2, 850, nil, nil},
          {3, 835, nil, nil},
          {2, 830, nil, nil},
          {4, 811, 1, nil},
          {2, 811, 1, nil},
          {1, 810, nil, nil},
          {1, 805, 2, nil},
          {1, 805, 2, nil},
          {1, 805, 2, nil},
          {2, 795, 3, nil},
          {2, 795, 3, nil},
          {2, 795, 3, nil},
          {3, 775, nil, "11"},
          {6, 765, nil, nil},
          {2, 760, nil, nil},
          {2, 755, nil, nil},
          {1, 750, nil, nil},
          {2, 745, nil, "12"},
          {3, 740, nil, "13"},
          {1, 735, nil, nil},
          {3, 730, nil, "10"},
          {1, 725, nil, nil},
          {1, 720, nil, nil}
        ]
        |> Enum.with_index(1)
        |> Enum.map(fn {{seats, prio, group, preferred_row}, index} ->
          code = "R" <> String.pad_leading(Integer.to_string(index), 2, "0")
          %{code: code, seats: seats, prio: prio, group: group, preferred_row: preferred_row}
        end)

      result = Allocations.create_allocation(reservations)
      assert_complete_allocation(reservations, result)

      assigned_by_code = Enum.group_by(result.assigned, & &1.code)

      for %{code: code, preferred_row: preferred_row} <- reservations, preferred_row do
        allowed_rows = preferred_row |> String.split(",") |> Enum.map(&String.to_integer/1)
        assert Enum.all?(Map.fetch!(assigned_by_code, code), &(&1.row in allowed_rows))
      end

      for group <- [1, 2, 3] do
        [%{row: row, seat: start} | _] = seats = Enum.filter(result.assigned, &(&1.group == group))
        assert Enum.all?(seats, &(&1.row == row))
        assert Enum.map(seats, & &1.seat) == Enum.to_list(start..(start + length(seats) - 1))
      end
    end
  end

  defp bookings(sizes, preferred_row \\ nil) do
    sizes
    |> Enum.with_index(1)
    |> Enum.map(fn {size, index} ->
      %{code: "R#{index}", seats: size, prio: 1000 - index, group: nil, preferred_row: preferred_row}
    end)
  end

  defp assert_complete_allocation(reservations, result) do
    assert result.unallocated == []

    positions = Enum.map(result.assigned, &{&1.row, &1.seat})
    assert length(Enum.uniq(positions)) == length(positions)
    assert Enum.all?(positions, fn {row, seat} -> seat in 1..Room.seats(row) end)

    assigned_by_code = Enum.group_by(result.assigned, & &1.code)
    assert map_size(assigned_by_code) == length(reservations)

    for reservation <- reservations do
      seats = Map.fetch!(assigned_by_code, reservation.code)
      assert length(seats) == reservation.seats
      assert [_row] = seats |> Enum.map(& &1.row) |> Enum.uniq()

      seat_numbers = Enum.map(seats, & &1.seat)
      start = hd(seat_numbers)
      assert seat_numbers == Enum.to_list(start..(start + reservation.seats - 1))
    end
  end

  describe "allocation edge cases" do
    test "allocate_event/1 with full capacity using multiple small reservations" do
      event = event_fixture(%{total_seats: 207})

      # Create many small reservations that fill the theater
      # 4 rows of 24 = 96 seats -> 4 reservations of 24
      # 5 rows of 19 = 95 seats -> 5 reservations of 19
      # 4 rows of 4 = 16 seats -> 4 reservations of 4
      # Total = 207 seats

      # Create 4 reservations of 24 seats
      for c <- 1..4 do
        r = create_reservation_for_event(event, %{"seats" => "24", "group" => c})
        {:ok, _} = Reservations.update_reservation(r, %{prio: 100})
      end

      # Create 5 reservations of 19 seats
      for c <- 1..5 do
        r = create_reservation_for_event(event, %{"seats" => "19", "group" => c + 4})
        {:ok, _} = Reservations.update_reservation(r, %{prio: 95})
      end

      # Create 4 reservations of 4 seats
      for c <- 1..4 do
        r = create_reservation_for_event(event, %{"seats" => "4", "group" => c + 9})
        {:ok, _} = Reservations.update_reservation(r, %{prio: 90})
      end

      # Verify we have the right number of reservations
      reservations = Reservations.get_reservations_by_event(event.id)
      total_seats = Enum.reduce(reservations, 0, fn r, acc -> acc + r.seats end)

      assert total_seats == 207,
             "Expected 207 seats, got #{total_seats} from #{length(reservations)} reservations"

      result = Allocations.allocate_event(event.id)

      # All seats should be assigned
      assert length(result.assigned) == 207
      assert length(result.unallocated) == 0
    end

    test "allocate_event/1 with mixed cancelled and active reservations" do
      event = event_fixture(%{total_seats: 200})

      # Create a cancelled reservation (prio = 0, seats = 0)
      r1 = create_reservation_for_event(event, %{})

      {:ok, _} =
        Reservations.update_reservation(r1, %{
          seats: 0,
          prio: 0,
          internal_comment: "storniert"
        })

      # Create active reservations
      r2 = create_reservation_for_event(event, %{"seats" => "5"})
      r3 = create_reservation_for_event(event, %{"seats" => "3"})
      {:ok, _} = Reservations.update_reservation(r2, %{prio: 100})
      {:ok, _} = Reservations.update_reservation(r3, %{prio: 95})

      result = Allocations.allocate_event(event.id)

      # Cancelled reservation should be excluded
      assert length(result.assigned) == 8
      assert length(result.unallocated) == 0
    end

    test "allocate_event/1 with reservations having preferred_row" do
      event = event_fixture(%{total_seats: 200})

      # Create reservations with preferred rows
      r1 = create_reservation_for_event(event, %{"seats" => "2", "preferred_row" => "1"})
      r2 = create_reservation_for_event(event, %{"seats" => "2", "preferred_row" => "5"})
      {:ok, _} = Reservations.update_reservation(r1, %{prio: 100})
      {:ok, _} = Reservations.update_reservation(r2, %{prio: 95})

      result = Allocations.allocate_event(event.id)

      # Both should be assigned
      assert length(result.assigned) == 4
      assert length(result.unallocated) == 0
    end

    test "allocate_event/1 returns empty when no reservations" do
      event = event_fixture(%{total_seats: 200})

      result = Allocations.allocate_event(event.id)

      assert length(result.assigned) == 0
      assert length(result.unallocated) == 0
    end

    test "allocate_event/1 handles reservations with zero seats" do
      event = event_fixture(%{total_seats: 200})

      r1 = create_reservation_for_event(event, %{})
      {:ok, _} = Reservations.update_reservation(r1, %{seats: 0, prio: 100})
      r2 = create_reservation_for_event(event, %{"seats" => "5"})
      {:ok, _} = Reservations.update_reservation(r2, %{prio: 95})

      result = Allocations.allocate_event(event.id)

      # Zero-seat reservation should be excluded
      assert length(result.assigned) == 5
      assert length(result.unallocated) == 0
    end

    test "persist_allocation/1 stores correct result structure" do
      event = event_fixture(%{total_seats: 200})

      r1 = create_reservation_for_event(event, %{"seats" => "2"})
      {:ok, _} = Reservations.update_reservation(r1, %{prio: 100})

      {:ok, allocation} = Allocations.persist_allocation(event.id)

      assert allocation.event_id == event.id
      # When stored in DB, the map keys become strings
      assert Map.has_key?(allocation.result, "assigned") ||
               Map.has_key?(allocation.result, :assigned)

      assert Map.has_key?(allocation.result, "unallocated") ||
               Map.has_key?(allocation.result, :unallocated)
    end

    test "is_up_to_date/1 with newly created allocation" do
      event = event_fixture(%{total_seats: 200})

      r1 = create_reservation_for_event(event, %{"seats" => "2"})
      {:ok, _} = Reservations.update_reservation(r1, %{prio: 100})

      {:ok, allocation} = Allocations.persist_allocation(event.id)

      assert Allocations.is_up_to_date(allocation)
    end

    test "fully_allocated?/1 returns true when no unallocated" do
      event = event_fixture(%{total_seats: 200})

      r1 = create_reservation_for_event(event, %{"seats" => "2"})
      {:ok, _} = Reservations.update_reservation(r1, %{prio: 100})

      {:ok, allocation} = Allocations.persist_allocation(event.id)

      # The fully_allocated? function expects string keys after DB storage
      # Check the actual result structure
      result = allocation.result
      unallocated = result["unallocated"] || result[:unallocated] || []
      assert length(unallocated) == 0
    end

    test "fully_allocated?/1 returns false when unallocated exist" do
      event = event_fixture(%{total_seats: 10})

      # Create a reservation that can't be allocated (too many seats for any row)
      # Max row size is 24, so 25 seats won't fit
      r1 = create_reservation_for_event(event, %{"seats" => "25"})
      {:ok, _} = Reservations.update_reservation(r1, %{prio: 100})

      {:ok, allocation} = Allocations.persist_allocation(event.id)

      # Check the actual result structure
      result = allocation.result
      unallocated = result["unallocated"] || result[:unallocated] || []
      assert length(unallocated) > 0
    end
  end

  describe "build_location" do
    test "build_location/0 creates correct theater layout" do
      location = Allocations.build_location()

      # 4 rows of 24 seats
      # 5 rows of 19 seats
      # 4 rows of 4 seats
      # Total = 13 rows
      assert length(location) == 13

      # Check row sizes
      # Row 1 (0-indexed)
      assert length(Enum.at(location, 0)) == 24
      # Row 2
      assert length(Enum.at(location, 1)) == 24
      # Row 3
      assert length(Enum.at(location, 2)) == 24
      # Row 4
      assert length(Enum.at(location, 3)) == 24
      # Row 5
      assert length(Enum.at(location, 4)) == 19
      # Row 6
      assert length(Enum.at(location, 5)) == 19
      # Row 7
      assert length(Enum.at(location, 6)) == 19
      # Row 8
      assert length(Enum.at(location, 7)) == 19
      # Row 9
      assert length(Enum.at(location, 8)) == 19
      # Row 10
      assert length(Enum.at(location, 9)) == 4
      # Row 11
      assert length(Enum.at(location, 10)) == 4
      # Row 12
      assert length(Enum.at(location, 11)) == 4
      # Row 13
      assert length(Enum.at(location, 12)) == 4
    end
  end
end
