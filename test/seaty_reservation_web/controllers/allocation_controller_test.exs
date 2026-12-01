defmodule SeatyReservationWeb.AllocationControllerTest do
  use SeatyReservationWeb.ConnCase

  alias SeatyReservation.Allocations
  alias SeatyReservation.Allocations.Allocation
  alias SeatyReservation.Repo
  alias SeatyReservation.Reservations
  import SeatyReservation.EventsFixtures

  setup do
    Gettext.put_locale(SeatyReservationWeb.Gettext, "de")
    :ok
  end

  test "uses default settings when the form parameters are omitted", %{conn: conn} do
    event = event_fixture()
    conn = editor_conn(conn)
    html = conn |> get(~p"/events/#{event}") |> html_response(200)
    document = Floki.parse_document!(html)
    assert Floki.text(Floki.find(document, "label[for=allocation-distance-range]")) =~ "Distance range"
    assert Floki.text(Floki.find(document, "label[for=allocation-search-budget]")) =~ "Search budget"
    assert html =~ ~r/name="distance_range"[^>]*>.*?<option selected value="8">/s
    assert html =~ ~r/name="search_budget"[^>]*>.*?<option selected value="10000">/s

    conn = post(conn, ~p"/events/#{event}/allocations")

    assert redirected_to(conn) == ~p"/events/#{event}"
    assert Phoenix.Flash.get(conn.assigns.flash, :info) == "Allocation created successfully."
    assert [allocation] = Allocations.list_allocations_by_event(event.id)
    assert allocation.result["search"] == %{
             "search_budget" => 10_000,
             "distance_range" => 8,
             "states_visited" => 0,
             "unallocated_groups" => 0,
             "outcome" => "complete"
           }
  end

  test "rejects unsupported settings without saving an allocation", %{conn: conn} do
    event = event_fixture()
    conn = editor_conn(conn)

    for params <- [%{"search_budget" => "50001"}, %{"distance_range" => "8x"}] do
      response = post(conn, ~p"/events/#{event}/allocations", params)

      assert redirected_to(response) == ~p"/events/#{event}"
      assert Phoenix.Flash.get(response.assigns.flash, :error) ==
               "Select a valid distance range and search budget."
    end

    assert Allocations.list_allocations_by_event(event.id) == []
  end

  test "warns when the search ends with unseated groups before the budget", %{conn: conn} do
    event = event_fixture()
    # The chosen row has four seats.
    reserve(event, 5, "10")
    conn = editor_conn(conn)
    response = post(conn, ~p"/events/#{event}/allocations", %{"distance_range" => "12"})

    assert Phoenix.Flash.get(response.assigns.flash, :warning) =~ "Try a different distance range."
    assert response |> get(~p"/events/#{event}") |> html_response(200) =~ "Try a different distance range."
    assert [allocation] = Allocations.list_allocations_by_event(event.id)
    assert %{"outcome" => "search_ended", "distance_range" => 12, "unallocated_groups" => 1} =
             allocation.result["search"]

    html = conn |> get(~p"/events/#{event}/allocations/#{allocation}") |> html_response(200)
    assert html =~ "Unseated groups 1"
    assert html =~ "Try a different distance range."

    doc = Floki.parse_document!(html)
    assert [details] = Floki.find(doc, "#tab-pane-0 details")
    assert details |> Floki.find("summary") |> Floki.text() |> String.trim() == "Search details"
    assert Floki.text(details) =~ "Distance range 12"

    balcony_diagrams = Floki.find(doc, "#tab-pane-0 svg:has(rect[data-row='10'])")
    assert length(balcony_diagrams) == 4
    assert Floki.text(Floki.find(doc, "#tab-pane-0")) =~ "Balcony Row 10"

    for {diagram, row} <- Enum.zip(balcony_diagrams, 10..13) do
      assert [_] = Floki.find(diagram, "path.stroke-text-secondary[fill=none]")
      assert Floki.attribute(diagram, "rect", "data-row") == ["10", "11", "12", "13"]
      assert Floki.attribute(diagram, "rect", "x") == ["6", "8", "10", "12"]
      assert length(Floki.find(diagram, "rect[y='2'][width='1'][height='3'].fill-border")) == 3
      assert Floki.attribute(diagram, "rect.fill-interactive", "data-row") == [to_string(row)]
    end
  end

  test "a larger budget visits more states with the same distance range and row restrictions",
       %{conn: conn} do
    event = event_fixture(%{total_seats: 207})
    for _ <- 1..5, do: reserve(event, 1)
    first = reserve(event, 19, "9")
    second = reserve(event, 19, "9")
    conn = editor_conn(conn)

    for budget <- [10_000, 25_000] do
      response =
        post(conn, ~p"/events/#{event}/allocations", %{"search_budget" => to_string(budget)})

      assert Phoenix.Flash.get(response.assigns.flash, :warning) =~ "A complete plan may still exist."
    end

    assert [_, _] = allocations = Allocations.list_allocations_by_event(event.id)

    assert allocations |> Enum.map(& &1.result["search"]["states_visited"]) |> Enum.sort() ==
             [10_000, 25_000]

    for allocation <- allocations do
      assert %{"distance_range" => 8, "outcome" => "budget_reached"} = summary =
               allocation.result["search"]

      assert summary["search_budget"] == summary["states_visited"]
      assert [%{"code" => code}] = allocation.result["unallocated"]
      assert code == second.code
      assert [%{"row" => 9} | _] = Enum.filter(allocation.result["assigned"], &(&1["code"] == first.code))
    end
  end

  test "shows older saved allocations without a search summary", %{conn: conn} do
    event = event_fixture()

    allocation =
      Repo.insert!(%Allocation{
        event_id: event.id,
        result: %{"assigned" => [], "unallocated" => [%{"code" => "R01", "seats" => 1, "group" => nil}]}
      })

    html =
      conn
      |> reader_conn()
      |> get(~p"/events/#{event}/allocations/#{allocation}")
      |> html_response(200)

    assert html =~ "R01"
    refute html =~ "States visited"
  end

  defp reserve(event, seats, preferred_row \\ nil) do
    {:ok, reservation} =
      Reservations.create_reservation(%{
        event_id: event.id,
        name: "Test Guest",
        contact: "guest@example.com",
        seats: seats,
        preferred_row: preferred_row
      })

    reservation
  end

  test "shows cards for active reservations only", %{conn: conn} do
    event = event_fixture()

    {:ok, active} =
      Reservations.create_reservation(%{
        event_id: event.id,
        name: "Active Guest",
        contact: "active@example.com",
        seats: 2,
        internal_comment: "Needs aisle seat"
      })

    {:ok, cancelled} =
      Reservations.create_reservation(%{
        event_id: event.id,
        name: "Cancelled Guest",
        contact: "cancelled@example.com",
        seats: 0
      })

    {:ok, allocation} = Allocations.persist_allocation(event.id)

    html =
      conn
      |> reader_conn()
      |> get(~p"/events/#{event}/allocations/#{allocation}")
      |> html_response(200)

    document = Floki.parse_document!(html)
    assert [tab] = Floki.find(document, "#tab-2[role=tab][aria-selected=false][tabindex='-1']")
    assert String.trim(Floki.text(tab)) == "Reservation cards"
    assert Floki.attribute(tab, "aria-controls") == ["tab-pane-2"]
    assert [_] = Floki.find(document, "#tab-pane-2.hidden[role=tabpanel][aria-labelledby=tab-2]")
    assert html =~ active.code
    assert html =~ "2"
    assert html =~ "Active Guest"
    assert html =~ "Needs aisle seat"
    refute html =~ cancelled.code
    refute html =~ "Cancelled Guest"
  end
end
