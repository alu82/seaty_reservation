defmodule SeatyReservation.WaitlistTest do
  use SeatyReservation.DataCase
  import SeatyReservation.EventsFixtures
  import SeatyReservation.ReservationsFixtures
  import Swoosh.TestAssertions
  alias SeatyReservation.Reservations

  test "staff can book a later party that fits and promote it exactly once" do
    event = event_fixture(%{datetime: ~N[2099-05-02 19:00:00], total_seats: 10})
    booking = reservation_fixture(%{"event_id" => event.id, "seats" => "8"})
    attrs = %{event_id: event.id, seats: 7, name: "Group", contact: "first@example.org", notice_minutes: 30}
    assert {:ok, first} = Reservations.join_waitlist(attrs)
    assert_email_sent()
    assert {:ok, second} = Reservations.join_waitlist(%{attrs | seats: 3, name: "Another guest"})
    assert second.id != first.id
    assert second.contact == first.contact
    assert_email_sent()
    assert {:ok, _} = Reservations.update_reservation(booking, %{seats: 7})
    assert {:error, :unavailable} = Reservations.promote_waitlist(event.id, first.id)
    assert {:error, :capacity} = Reservations.book_public(%{attrs | seats: 1})
    assert {:ok, reservation} = Reservations.promote_waitlist(event.id, second.id)
    assert reservation.seats == 3
    assert reservation.token
    assert {:error, :unavailable} = Reservations.promote_waitlist(event.id, second.id)
    assert [remaining] = Reservations.waiting_list(event.id)
    assert remaining.id == first.id
  end

  test "an expired entry releases the next party without a scheduled job" do
    event = event_fixture(%{datetime: ~N[2099-05-02 19:00:00], total_seats: 5})
    original = reservation_fixture(%{"event_id" => event.id, "seats" => "4"})
    attrs = %{event_id: event.id, name: "Guest", contact: "guest@example.org", seats: 4, notice_minutes: 30}
    {:ok, first} = Reservations.join_waitlist(attrs)
    {:ok, next} = Reservations.join_waitlist(%{attrs | contact: "next@example.org", seats: 2})
    first |> Ecto.Changeset.change(expires_at: ~N[2000-01-01 12:00:00]) |> SeatyReservation.Repo.update!()
    assert {:ok, _} = Reservations.update_reservation(original, %{seats: 3})
    assert [current] = Reservations.waiting_list(event.id)
    assert current.id == next.id
    assert {:error, :unavailable} = Reservations.promote_waitlist(event.id, first.id)
    assert {:ok, _} = Reservations.promote_waitlist(event.id, next.id)
  end

  test "checks deadline, event capacity and direct availability at insertion" do
    event = event_fixture(%{datetime: NaiveDateTime.add(NaiveDateTime.from_erl!(:calendar.local_time()), 3600), total_seats: 5})
    attrs = %{event_id: event.id, name: "Guest", contact: "guest@example.org", seats: 4, notice_minutes: 30}
    assert {:error, :available} = Reservations.join_waitlist(attrs)
    assert {:error, :closed} = Reservations.join_waitlist(Map.put(attrs, :notice_minutes, 1_440))
    assert {:error, :invalid} = Reservations.join_waitlist(Map.put(attrs, :notice_minutes, 120))
    assert {:error, :invalid} = Reservations.join_waitlist(%{attrs | seats: 6})
    refute_email_sent()
  end

  test "each notice option sets its deadline before the performance" do
    event = event_fixture(%{datetime: ~N[2099-05-08 19:00:00], total_seats: 5})
    reservation_fixture(%{"event_id" => event.id, "seats" => "5"})

    for {minutes, deadline} <- [
          {30, ~N[2099-05-08 18:30:00]},
          {1_440, ~N[2099-05-07 19:00:00]},
          {2_880, ~N[2099-05-06 19:00:00]},
          {4_320, ~N[2099-05-05 19:00:00]},
          {10_080, ~N[2099-05-01 19:00:00]}
        ] do
      attrs = %{
        "event_id" => event.id,
        "name" => "Guest",
        "contact" => "guest-#{minutes}@example.org",
        "seats" => 1,
        "notice_minutes" => Integer.to_string(minutes)
      }

      assert {:ok, %{expires_at: ^deadline}} = Reservations.join_waitlist(attrs)
    end
  end
end
