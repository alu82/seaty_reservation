defmodule SeatyReservation.SeedsTest do
  use SeatyReservation.DataCase

  alias SeatyReservation.{Events, Productions}

  test "seeds create bookable events with a production and can be run again" do
    seeds = Path.expand("../../priv/repo/seeds.exs", __DIR__)
    Code.eval_file(seeds)

    assert [%{name: "Development"} = production] = Productions.list_productions()
    events = Events.list_events()
    assert length(events) == 6
    assert Enum.sort(Enum.map(events, & &1.code)) == ~w(DEV1 DEV2 DEV3 DEV4 DEV5 DEV6)

    for event <- events do
      assert event.production_id == production.id
      assert event.total_seats == 191
      assert event.active
      assert NaiveDateTime.compare(event.datetime, NaiveDateTime.utc_now()) == :gt
    end

    Code.eval_file(seeds)
    assert Events.list_events() == events
    assert Productions.list_productions() == [production]
  end
end
