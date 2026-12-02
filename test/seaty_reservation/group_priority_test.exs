defmodule SeatyReservation.GroupPriorityTest do
  use SeatyReservation.DataCase

  alias SeatyReservation.Reservations
  import SeatyReservation.EventsFixtures
  import SeatyReservation.ReservationsFixtures

  test "weights the rounded priority by seats in either direction" do
    for {first_seats, second_seats, expected} <- [{10, 1, 994}, {1, 10, 981}, {1, 1, 988}] do
      event = event_fixture()
      first = booking(event, first_seats, 995)
      second = booking(event, second_seats, 980)

      {group, preview} = save(event, nil, [first, second])
      assert preview.priority == expected

      for member <- Reservations.get_reservations_by_event(event.id) do
        assert member.prio == expected
        assert member.group == group.number
        assert member.reservation_group_id == group.id
      end
    end
  end

  test "adds members, sets priority, removes members, and deletes only the group" do
    event = event_fixture()
    first = booking(event, 5, 995)
    second = booking(event, 5, 995)
    third = booking(event, 1, 980)
    {group, _} = save(event, nil, [first, second])
    {^group, review} = save(event, group, [first, second, third])
    assert review.priority == 994

    assert {:ok, ^group} = Reservations.set_group_priority(event, group, "990")
    {^group, review} = save(event, group, [first, second])
    assert review.priority == 990
    assert %{reservation_group_id: nil, prio: 990} = Reservations.get_reservation!(third.id)

    assert {:ok, _} = Reservations.delete_group(event, group)
    assert Reservations.list_reservation_groups(event.id) == []

    for original <- [first, second, third] do
      assert %{reservation_group_id: nil, prio: 990} = saved = Reservations.get_reservation!(original.id)
      assert {saved.code, saved.token, saved.seats} == {original.code, original.token, original.seats}
    end

    {next_group, _} = save(event, nil, [first, second])
    assert next_group.number == group.number + 1
  end

  test "cancellation unlinks the booking and dissolves a group with one survivor" do
    event = event_fixture()
    [first, second, third] = for _ <- 1..3, do: booking(event, 2, 990)
    {group, _} = save(event, nil, [first, second, third])

    assert {:ok, %{seats: 0, prio: 0, reservation_group_id: nil}} =
             Reservations.update_reservation(first, %{seats: 0, prio: 0})

    assert [^group] = Reservations.list_reservation_groups(event.id)
    assert Reservations.get_reservation!(second.id).prio == 990

    assert {:ok, _} = Reservations.update_reservation(second, %{seats: 0, prio: 0})
    assert Reservations.list_reservation_groups(event.id) == []
    assert %{prio: 990, reservation_group_id: nil} = Reservations.get_reservation!(third.id)
  end

  test "a membership edit with one survivor also dissolves the group" do
    event = event_fixture()
    first = booking(event, 2, 990)
    second = booking(event, 2, 990)
    {group, _} = save(event, nil, [first, second])

    assert {:dissolved, %{dissolving: true}} = save(event, group, [first])
    for booking <- [first, second] do
      assert %{prio: 990, reservation_group_id: nil} = Reservations.get_reservation!(booking.id)
    end
  end

  test "rejects stale, cross-performance, cancelled and already grouped selections" do
    event = event_fixture()
    first = booking(event, 2, 990)
    second = booking(event, 2, 985)
    foreign = booking(event_fixture(), 2, 990)
    assert {:error, :invalid_selection} = Reservations.review_group(event, nil, ids([first, foreign]))

    ids = ids([first, second])
    assert {:ok, review} = Reservations.review_group(event, nil, ids)
    assert {:ok, _} = Reservations.update_reservation(first, %{seats: 3})
    assert {:error, :stale} = Reservations.save_group(event, nil, ids, review.snapshot)
    assert Reservations.list_reservation_groups(event.id) == []

    assert {:ok, _} = Reservations.update_reservation(first, %{seats: 0})
    assert {:error, :invalid_selection} = Reservations.review_group(event, nil, ids)

    third = booking(event, 2, 982)
    {group, _} = save(event, nil, [second, third])
    assert {:error, :invalid_selection} = Reservations.review_group(event, nil, ids([second, third]))
    assert {:error, %Ecto.Changeset{}} = Reservations.update_reservation(second, %{prio: 42})
    assert {:error, %Ecto.Changeset{}} = Reservations.update_reservation(second, %{event_id: foreign.event_id})

    assert {:ok, _} = Reservations.delete_reservation(second)
    assert Reservations.list_reservation_groups(event.id) == []
    assert {:error, :stale} = Reservations.review_group(event, group, [])
  end

  defp booking(event, seats, priority) do
    booking = reservation_fixture(%{"event_id" => event.id, "seats" => seats})
    {:ok, updated} = Reservations.update_reservation(booking, %{prio: priority})
    updated
  end

  defp ids(members), do: Enum.map(members, &to_string(&1.id))

  defp save(event, group, members) do
    ids = ids(members)
    assert {:ok, review} = Reservations.review_group(event, group, ids)
    assert {:ok, result} = Reservations.save_group(event, group, ids, review.snapshot)
    {result, review}
  end
end
