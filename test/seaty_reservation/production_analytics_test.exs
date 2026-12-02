defmodule SeatyReservation.ProductionAnalyticsTest do
  use SeatyReservation.DataCase

  import SeatyReservation.ProductionsFixtures
  import SeatyReservation.EventsFixtures
  alias SeatyReservation.{Productions, Repo}
  alias SeatyReservation.Reservations.Reservation

  defp reservation(event, seats, created_at) do
    Repo.insert!(%Reservation{
      event_id: event.id, seats: seats, inserted_at: created_at,
      code: "AN#{System.unique_integer([:positive])}", prio: if(seats > 0, do: 995, else: 0)
    })
  end

  test "aggregates each event's capacity once and scopes every metric to the production" do
    production = production_fixture()
    first = event_fixture(%{production_id: production.id, total_seats: 10})
    second = event_fixture(%{production_id: production.id, total_seats: 30, active: false})
    event_fixture(%{production_id: production.id, total_seats: 0})
    reservation(first, 3, ~N[2026-10-05 10:00:00])
    reservation(first, 5, ~N[2026-10-05 12:00:00])
    reservation(second, 6, ~N[2026-10-19 10:00:00])
    reservation(second, 0, ~N[2025-01-01 10:00:00])
    reservation(event_fixture(), 20, ~N[2024-01-01 10:00:00])

    analytics = Productions.analytics(production)
    assert analytics.event_count == 3
    assert analytics.total_capacity == 40
    assert analytics.reserved_seats == 14
    assert analytics.occupancy == 35.0
    assert analytics.remaining_capacity == 26
    assert analytics.active_count == 3
    assert analytics.cancelled_count == 1
    assert_in_delta analytics.average_party_size, 14 / 3, 0.0001
    assert analytics.activity == [
      %{week: ~D[2026-10-05], weekly: 8, cumulative: 8},
      %{week: ~D[2026-10-12], weekly: 0, cumulative: 8},
      %{week: ~D[2026-10-19], weekly: 6, cumulative: 14}
    ]
  end

  test "empty productions and zero-capacity events have finite zero metrics" do
    production = production_fixture()
    for count <- [0, 1] do
      if count == 1, do: event_fixture(%{production_id: production.id, total_seats: 0})
      analytics = Productions.analytics(production)
      assert analytics.event_count == count
      assert analytics.total_capacity == 0
      assert analytics.reserved_seats == 0
      assert analytics.remaining_capacity == 0
      assert analytics.occupancy == 0.0
      assert analytics.average_party_size == 0.0
      assert analytics.active_count == 0
      assert analytics.cancelled_count == 0
      assert analytics.activity == []
    end
  end

  test "activity uses current seats and excludes cancelled and permanently deleted records" do
    production = production_fixture()
    event = event_fixture(%{production_id: production.id})
    changed = reservation(event, 2, ~N[2025-12-28 23:59:59])
    cancelled = reservation(event, 5, ~N[2025-12-29 00:00:00])
    deleted = reservation(event, 4, ~N[2020-01-01 00:00:00])
    reservation(event, 3, ~N[2025-12-29 00:00:00])
    changed |> Ecto.Changeset.change(seats: 7) |> Repo.update!()
    cancelled |> Ecto.Changeset.change(seats: 0, prio: 0, internal_comment: "storniert") |> Repo.update!()
    Repo.delete!(deleted)

    analytics = Productions.analytics(production)
    assert analytics.reserved_seats == 10
    assert analytics.active_count == 2
    assert analytics.cancelled_count == 1
    assert analytics.average_party_size == 5.0
    assert analytics.activity == [
      %{week: ~D[2025-12-22], weekly: 7, cumulative: 7},
      %{week: ~D[2025-12-29], weekly: 3, cumulative: 10}
    ]
  end

  test "cancelled-only productions do not invent activity or average party size" do
    production = production_fixture()
    event = event_fixture(%{production_id: production.id})
    reservation(event, 0, ~N[2025-01-01 00:00:00])
    analytics = Productions.analytics(production)
    assert analytics.active_count == 0
    assert analytics.cancelled_count == 1
    assert analytics.average_party_size == 0.0
    assert analytics.activity == []
  end
end
