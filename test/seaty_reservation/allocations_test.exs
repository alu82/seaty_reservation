defmodule SeatyReservation.AllocationsTest do
  use SeatyReservation.DataCase

  alias SeatyReservation.Allocations
  alias SeatyReservation.Room

  describe "allocations" do
    test "allocate_event/1 returns assigned and unallocated reservations" do
      # Create an event with enough seats
      event = SeatyReservation.EventsFixtures.event_fixture(%{total_seats: 200})

      # Create reservations that can be allocated
      _reservation1 =
        SeatyReservation.ReservationsFixtures.reservation_fixture(%{
          "event_id" => event.id,
          "seats" => 2,
          "code" => "R001",
          "prio" => 100
        })

      _reservation2 =
        SeatyReservation.ReservationsFixtures.reservation_fixture(%{
          "event_id" => event.id,
          "seats" => 3,
          "group" => 2,
          "code" => "R002",
          "prio" => 95
        })

      # Call allocation
      result = Allocations.allocate_event(event.id)

      # Should have assigned reservations
      assert Map.has_key?(result, :assigned)
      assert Map.has_key?(result, :unallocated)

      # All reservations should be assigned (2 + 3 = 5 seats, event has 200)
      # 2 seats for R001 + 3 seats for R002
      assert length(result.assigned) == 5
      assert length(result.unallocated) == 0
    end

    test "allocate_event/1 handles unallocated reservations" do
      event = SeatyReservation.EventsFixtures.event_fixture(%{total_seats: 207})

      # Create a reservation that needs more contiguous seats than any row has
      # Max row size is 24, so requesting 25 seats won't fit
      _reservation1 =
        SeatyReservation.ReservationsFixtures.reservation_fixture(%{
          "event_id" => event.id,
          "seats" => 25,
          "code" => "R001",
          "prio" => 100
        })

      result = Allocations.allocate_event(event.id)

      # Reservation needing 25 contiguous seats should be unallocated
      assert length(result.unallocated) == 1
      assert hd(result.unallocated).seats == 25
    end

    test "allocate_event/1 handles multiple unallocated reservations in same group separately" do
      event = SeatyReservation.EventsFixtures.event_fixture(%{total_seats: 207})

      # Create two reservations in the same group that cannot be allocated
      # Max row size is 24, so requesting 25 seats won't fit
      reservation1 =
        SeatyReservation.ReservationsFixtures.reservation_fixture(%{
          "event_id" => event.id,
          "seats" => 25,
          "prio" => 100
        })

      reservation2 =
        SeatyReservation.ReservationsFixtures.reservation_fixture(%{
          "event_id" => event.id,
          "seats" => 25,
          "prio" => 100
        })

      ids = Enum.map([reservation1, reservation2], &to_string(&1.id))
      {:ok, review} = SeatyReservation.Reservations.review_group(event, nil, ids)
      {:ok, group} = SeatyReservation.Reservations.save_group(event, nil, ids, review.snapshot)

      result = Allocations.allocate_event(event.id)

      # Both reservations should be unallocated as separate entries
      assert length(result.unallocated) == 2

      # Check that both entries have the correct seat counts
      seats_list = Enum.map(result.unallocated, & &1.seats)
      assert Enum.sort(seats_list) == [25, 25]

      # Both should have group 1
      assert Enum.all?(result.unallocated, &(&1.group == group.number))

      # Check that the codes match the original reservations
      codes = Enum.map(result.unallocated, & &1.code)
      assert reservation1.code in codes
      assert reservation2.code in codes
    end

    test "group_reservations_by_priority/1 groups reservations correctly by priority and group" do
      # Create test reservations as structs
      # Note: We need to create structs manually since fixtures go to DB
      # But for unit testing the grouping function, we can use maps

      # Reservation 1: 2 seats, prio 300, group nil
      res1 = %SeatyReservation.Reservations.Reservation{
        code: "R001",
        seats: 2,
        prio: 300,
        group: nil
      }

      # Reservation 2: 3 seats, prio 299, group 1
      res2 = %SeatyReservation.Reservations.Reservation{
        code: "R002",
        seats: 3,
        prio: 299,
        group: 1
      }

      # Reservation 3: 5 seats, prio 298, group 1
      res3 = %SeatyReservation.Reservations.Reservation{
        code: "R003",
        seats: 5,
        prio: 298,
        group: 1
      }

      # Reservation 4: 2 seats, prio 295, group nil
      res4 = %SeatyReservation.Reservations.Reservation{
        code: "R004",
        seats: 2,
        prio: 295,
        group: nil
      }

      # Call the grouping function
      groups = Allocations.group_reservations_by_priority([res1, res2, res3, res4])

      # Should have 3 groups
      assert length(groups) == 3

      # First group: R001 with 2 seats
      first_group = hd(groups)
      assert length(first_group) == 2
      assert Enum.all?(first_group, &(&1 == "R001"))

      # Second group: R002 (3 seats) + R003 (5 seats) = 8 seats, same group 1
      second_group = Enum.at(groups, 1)
      assert length(second_group) == 8
      assert Enum.count(second_group, &(&1 == "R002")) == 3
      assert Enum.count(second_group, &(&1 == "R003")) == 5

      # Verify priority order within group: R002 (prio 299) should come before R003 (prio 298)
      # Find the first occurrence of R002 and R003 in the second group
      r002_index = Enum.find_index(second_group, &(&1 == "R002"))
      r003_index = Enum.find_index(second_group, &(&1 == "R003"))
      assert r002_index < r003_index

      # Third group: R004 with 2 seats
      third_group = Enum.at(groups, 2)
      assert length(third_group) == 2
      assert Enum.all?(third_group, &(&1 == "R004"))
    end

    test "equal-priority bookings do not split a seating group" do
      reservations = [
        %{prio: 994, code: "A", group: 1, seats: 1},
        %{prio: 994, code: "B", group: nil, seats: 1},
        %{prio: 994, code: "C", group: 1, seats: 1}
      ]

      assert Allocations.group_reservations_by_priority(reservations) == [["A", "C"], ["B"]]
    end

    test "validate_options/2 rejects even-sized reservations starting on even seats (1-indexed)" do
      # Build a location with enough free seats
      location = SeatyReservation.Allocations.build_location()

      # Test case: 2 seats starting at seat 1 (0-indexed) which is seat 2 (1-indexed) - should be rejected
      # In 0-indexed: seat_nr=1 is odd, number_of_seats=2 is even
      # The validation should reject this because rem(2, 2) == 0 && rem(1, 2) == 1

      # Create an option that starts at row 0, seat 1 (0-indexed) = row 1, seat 2 (1-indexed)
      # This is 2 seats: seats 1 and 2 (0-indexed) = seats 2 and 3 (1-indexed)
      # Since 2 seats is even and starts at odd 0-indexed seat, it should be rejected
      options = [
        # row 0, seat 1 to 2 (0-indexed), distance 0
        {0, 1, 2, 0}
      ]

      valid_options = SeatyReservation.Allocations.validate_options(location, options)

      # This option should be filtered out
      assert length(valid_options) == 0

      # Test case: 2 seats starting at seat 0 (0-indexed) which is seat 1 (1-indexed) - should be valid
      # In 0-indexed: seat_nr=0 is even, number_of_seats=2 is even
      # The validation should accept this because rem(2, 2) == 0 && rem(0, 2) == 0 (not 1)
      options2 = [
        # row 0, seat 0 to 1 (0-indexed), distance 0
        {0, 0, 1, 0}
      ]

      valid_options2 = SeatyReservation.Allocations.validate_options(location, options2)

      # This option should be valid
      assert length(valid_options2) == 1
      assert hd(valid_options2) == {0, 0, 1, 0}
    end
  end

  describe "row wishes parsing" do
    test "handles comma-separated values" do
      # Create an event with enough seats
      event = SeatyReservation.EventsFixtures.event_fixture(%{total_seats: 200})

      # Create reservation 1: 20 seats, prio 100, row_wishes "1,4"
      res1 =
        SeatyReservation.ReservationsFixtures.reservation_fixture(%{
          "event_id" => event.id,
          "seats" => 10,
          "group" => nil,
          "prio" => 100,
          "preferred_row" => "1,4"
        })

      # Create reservation 2: 3 seats, prio 99, row_wishes "1,4"
      res2 =
        SeatyReservation.ReservationsFixtures.reservation_fixture(%{
          "event_id" => event.id,
          "seats" => 4,
          "group" => nil,
          "prio" => 99,
          "preferred_row" => "1,4"
        })

      # Call allocation
      result = Allocations.allocate_event(event.id)

      # Find allocations for RES1 and RES2
      res1_allocations = Enum.filter(result.assigned, &(&1.code == res1.code))
      res2_allocations = Enum.filter(result.assigned, &(&1.code == res2.code))

      # RES1 should be allocated (20 seats should fit in row 1 which has 24 seats)
      assert length(res1_allocations) == 10

      # RES2 should be allocated (3 seats should fit in row 4 which has 19 seats)
      assert length(res2_allocations) == 4

      # Check that RES1 is allocated in row 1
      res1_rows = Enum.map(res1_allocations, & &1.row) |> Enum.uniq()
      assert res1_rows == [1], "RES1 should be allocated in row 1, got: #{inspect(res1_rows)}"

      # Check that RES2 is allocated in row 4
      res2_rows = Enum.map(res2_allocations, & &1.row) |> Enum.uniq()
      assert res2_rows == [4], "RES2 should be allocated in row 4, got: #{inspect(res2_rows)}"
    end
  end

  describe "allocation persistence" do
    test "persist_allocation/1 creates and persists an allocation" do
      event = SeatyReservation.EventsFixtures.event_fixture(%{total_seats: 200})

      # Create reservations
      _reservation1 =
        SeatyReservation.ReservationsFixtures.reservation_fixture(%{
          "event_id" => event.id,
          "seats" => 2,
          "code" => "R001",
          "prio" => 100
        })

      _reservation2 =
        SeatyReservation.ReservationsFixtures.reservation_fixture(%{
          "event_id" => event.id,
          "seats" => 3,
          "group" => 2,
          "code" => "R002",
          "prio" => 95
        })

      # Persist allocation
      {:ok, allocation} = SeatyReservation.Allocations.persist_allocation(event.id)

      # Check it was saved
      assert allocation.event_id == event.id
      assert Map.has_key?(allocation.result, :assigned)
      assert Map.has_key?(allocation.result, :unallocated)
      assert length(allocation.result.assigned) == 5
    end

    test "list_allocations_by_event/1 returns allocations for an event" do
      event = SeatyReservation.EventsFixtures.event_fixture(%{total_seats: 200})

      # Create a reservation
      _reservation =
        SeatyReservation.ReservationsFixtures.reservation_fixture(%{
          "event_id" => event.id,
          "seats" => 2,
          "code" => "R001",
          "prio" => 100
        })

      # Create allocation
      {:ok, _allocation1} = SeatyReservation.Allocations.persist_allocation(event.id)
      {:ok, _allocation2} = SeatyReservation.Allocations.persist_allocation(event.id)

      allocations = SeatyReservation.Allocations.list_allocations_by_event(event.id)
      assert length(allocations) == 2
    end

    test "get_allocation!/1 retrieves a specific allocation" do
      event = SeatyReservation.EventsFixtures.event_fixture(%{total_seats: 200})

      # Create a reservation
      _reservation =
        SeatyReservation.ReservationsFixtures.reservation_fixture(%{
          "event_id" => event.id,
          "seats" => 2,
          "code" => "R001",
          "prio" => 100
        })

      # Create allocation
      {:ok, allocation} = SeatyReservation.Allocations.persist_allocation(event.id)

      # Retrieve it
      retrieved = SeatyReservation.Allocations.get_allocation!(allocation.id)
      assert retrieved.id == allocation.id
      assert retrieved.event_id == event.id
    end

    test "delete_allocation/1 deletes an allocation" do
      event = SeatyReservation.EventsFixtures.event_fixture(%{total_seats: 200})

      # Create a reservation
      _reservation =
        SeatyReservation.ReservationsFixtures.reservation_fixture(%{
          "event_id" => event.id,
          "seats" => 2,
          "code" => "R001",
          "prio" => 100
        })

      # Create allocation
      {:ok, allocation} = SeatyReservation.Allocations.persist_allocation(event.id)

      # Delete it
      {:ok, _} = SeatyReservation.Allocations.delete_allocation(allocation)

      # Verify it's gone
      assert_raise Ecto.NoResultsError, fn ->
        SeatyReservation.Allocations.get_allocation!(allocation.id)
      end
    end

    test "is_up_to_date/1 returns true when allocation is newer than reservations" do
      event = SeatyReservation.EventsFixtures.event_fixture(%{total_seats: 200})

      # Create a reservation
      _reservation =
        SeatyReservation.ReservationsFixtures.reservation_fixture(%{
          "event_id" => event.id,
          "seats" => 2,
          "code" => "R001",
          "prio" => 100
        })

      # Small delay to ensure allocation is created after reservation
      Process.sleep(500)
      # Create allocation
      {:ok, allocation} = SeatyReservation.Allocations.persist_allocation(event.id)

      # Should be up to date since allocation was created after reservation
      assert SeatyReservation.Allocations.is_up_to_date(allocation)
    end

    test "is_up_to_date/1 returns false when reservation is updated after allocation" do
      event = SeatyReservation.EventsFixtures.event_fixture(%{total_seats: 200})

      # Create a reservation
      reservation =
        SeatyReservation.ReservationsFixtures.reservation_fixture(%{
          "event_id" => event.id,
          "seats" => 2,
          "code" => "R001",
          "prio" => 100
        })

      # Create allocation
      {:ok, allocation} = SeatyReservation.Allocations.persist_allocation(event.id)

      # Ensure allocation is up to date initially
      assert SeatyReservation.Allocations.is_up_to_date(allocation)

      # Small delay to ensure updated_at is after allocation
      Process.sleep(1000)

      # Update the reservation (this will change its updated_at)
      {:ok, _} = SeatyReservation.Reservations.update_reservation(reservation, %{seats: 3})

      # Now allocation should not be up to date
      refute SeatyReservation.Allocations.is_up_to_date(allocation)
    end

    test "is_up_to_date/1 returns false when reservation is created after allocation" do
      event = SeatyReservation.EventsFixtures.event_fixture(%{total_seats: 200})
      {:ok, allocation} = SeatyReservation.Allocations.persist_allocation(event.id)

      reservation =
        SeatyReservation.ReservationsFixtures.reservation_fixture(%{
          "event_id" => event.id,
          "seats" => 2,
          "code" => "R001",
          "prio" => 100
        })

      allocation_time = ~N[2026-08-22 19:54:21]
      reservation_time = ~N[2026-09-17 20:36:30]

      Repo.update_all(from(a in SeatyReservation.Allocations.Allocation, where: a.id == ^allocation.id),
        set: [inserted_at: allocation_time]
      )

      Repo.update_all(from(r in SeatyReservation.Reservations.Reservation, where: r.id == ^reservation.id),
        set: [updated_at: reservation_time]
      )

      allocation = Allocations.get_allocation!(allocation.id)
      refute Allocations.is_up_to_date(allocation)
    end

    test "two 4-seat reservations allocate into category-1 rows" do
      event = SeatyReservation.EventsFixtures.event_fixture(%{total_seats: 200})

      _r1 =
        SeatyReservation.ReservationsFixtures.reservation_fixture(%{
          "event_id" => event.id,
          "seats" => 4,
          "code" => "R001",
          "prio" => 100
        })

      _r2 =
        SeatyReservation.ReservationsFixtures.reservation_fixture(%{
          "event_id" => event.id,
          "seats" => 4,
          "group" => 2,
          "code" => "R002",
          "prio" => 95
        })

      result = Allocations.allocate_event(event.id)

      assert length(result.assigned) == 8
      assert length(result.unallocated) == 0

      category_1_rows =
        Room.rows()
        |> Enum.filter(fn {_row, %{category: c}} -> c == 1 end)
        |> Enum.map(fn {row, _} -> row end)

      assigned_rows = Enum.map(result.assigned, & &1.row) |> Enum.uniq()

      assert assigned_rows -- category_1_rows == [],
             "expected all assigned rows #{inspect(assigned_rows)} to be category-1 rows #{inspect(category_1_rows)}"
    end
  end
end
