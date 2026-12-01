defmodule SeatyReservationWeb.EventControllerTest do
  use SeatyReservationWeb.ConnCase

  import SeatyReservation.EventsFixtures
  import SeatyReservation.ReservationsFixtures

  alias SeatyReservation.Reservations

  @create_attrs %{active: true, datetime: ~N[2023-09-10 21:17:00], total_seats: 42, code: "TEST"}
  @update_attrs %{active: false, datetime: ~N[2023-09-11 21:17:00], total_seats: 43}
  @invalid_attrs %{active: nil, datetime: nil, total_seats: nil, production_id: nil}

  describe "index" do
    test "lists all events", %{conn: conn} do
      event = event_fixture(%{code: "ON", total_seats: 10, datetime: ~N[2099-05-02 19:00:00]})
      other = event_fixture(%{code: "OFF", active: false, waitlist_enabled: false, total_seats: 0})
      full = event_fixture(%{code: "FULL", total_seats: 2})
      reservation_fixture(%{"event_id" => event.id, "seats" => "3"})
      reservation_fixture(%{"event_id" => event.id, "seats" => "2"})
      reservation_fixture(%{"event_id" => full.id, "seats" => "2"})

      assert {:ok, _} = Reservations.join_waitlist(%{
               event_id: event.id,
               name: "Waiting guest",
               contact: "party@example.org",
               seats: 6,
               notice_minutes: 30
             })
      assert Reservations.public_availability(event) == 0

      conn =
        conn
        |> editor_conn()
        |> get(~p"/events")

      page = html_response(conn, 200)
      document = Floki.parse_document!(page)
      assert [heading] = Floki.find(document, "main header h1")
      assert heading |> Floki.text() |> String.trim() == "Events"
      assert Enum.map(Floki.find(document, "thead th"), &(&1 |> Floki.text() |> String.trim())) ==
               ["Event", "Occupancy", "Remaining capacity", "Status", "Actions"]
      assert Floki.find(document, "[data-table-details], [data-table-expand]") == []
      refute page =~ "Total reserved seats"

      for {listed, reserved, status, waitlist, sold_out?} <- [
            {event, 5, "Active", "Waiting list enabled", false},
            {other, 0, "Inactive", "Waiting list disabled", false},
            {full, 2, "Active", "Waiting list enabled", true}
          ] do
        path = ~p"/events/#{listed}"
        remaining = listed.total_seats - reserved
        assert [row] = Floki.find(document, "#event-#{listed.id}")
        assert [entity] = Floki.find(row, ".event-identity a[href='#{path}']")
        datetime = Calendar.strftime(listed.datetime, "%d.%m.%Y %H:%M")
        assert Floki.text(entity) |> String.trim() == "#{listed.code} · #{datetime}"
        assert Floki.text(Floki.find(row, "figcaption")) =~ "#{reserved} reserved seats"
        assert Floki.text(Floki.find(row, "figcaption")) =~ "#{listed.total_seats} total seats"
        assert Floki.text(Floki.find(row, ".event-occupancy p")) =~ "#{remaining} remaining"
        assert Floki.text(Floki.find(row, "td:nth-child(3)")) |> String.trim() == to_string(remaining)
        assert Floki.text(Floki.find(row, ".event-status span.inline-flex")) |> String.trim() == status
        assert Floki.text(Floki.find(row, ".event-status p:first-of-type")) =~ waitlist
        assert (Floki.text(row) =~ "Sold out") == sold_out?
        assert Floki.attribute(row, "[role=menu] a", "href") ==
                 [
                   ~p"/reservations?event_id=#{listed.id}",
                   "#{path}#waiting-list-heading",
                   "#{path}#allocations-heading",
                   "#{path}/edit"
                 ]
        assert [_] = Floki.find(row, "[data-table-actions] > div > button[popovertarget='event-#{listed.id}-actions'] .hero-ellipsis-horizontal")
        assert Floki.attribute(row, "a[href='#{path}/edit']", "role") == ["menuitem"]
        assert length(Floki.find(row, "a[href='#{path}/edit']")) == 1
        assert Floki.find(row, "button[data-method=delete]") == []
      end
    end

    test "production tabs scope the listing on the existing staff route", %{conn: conn} do
      {:ok, production} = SeatyReservation.Productions.create_production(%{name: "The selected play"})
      shown = event_fixture(%{production_id: production.id})
      hidden = event_fixture()
      scope = ~p"/events?production_id=#{production}"

      assert redirected_to(get(conn, scope)) == "/users/log_in"

      reader = reader_conn(conn)
      page = get(reader, scope) |> html_response(200) |> Floki.parse_document!()
      tabs = Floki.find(page, "main nav[aria-label='Filter events by production']")
      assert Floki.attribute(tabs, "a[aria-current=page]", "href") == [scope]
      assert tabs |> Floki.find("a[aria-current=page]") |> Floki.text() |> String.trim() == production.name
      assert tabs |> Floki.find("a[href='/events']") |> Floki.text() |> String.trim() == "All productions"
      assert Floki.attribute(page, "#events .event-identity a", "href") == [~p"/events/#{shown}"]
      assert Floki.find(page, "a[href='/events/new']") == []
      assert Floki.attribute(page, "#events [role=menu] a", "href") ==
               [
                 ~p"/reservations?event_id=#{shown}",
                 ~p"/events/#{shown}" <> "#waiting-list-heading",
                 ~p"/events/#{shown}" <> "#allocations-heading"
               ]
      assert Floki.find(page, "#events [role=menu] button[data-method=delete], #events a[href='/events/#{shown.id}/edit']") == []

      all = get(reader, ~p"/events") |> html_response(200) |> Floki.parse_document!()
      assert Floki.attribute(all, "main nav a[aria-current=page]", "href") == [~p"/events"]
      assert Floki.attribute(all, "#events .event-identity a", "href") |> Enum.sort() ==
               Enum.sort([~p"/events/#{shown}", ~p"/events/#{hidden}"])
      assert Floki.text(Floki.find(all, "#events .event-identity p")) =~ production.name
    end

    test "shows the empty state when there are no events", %{conn: conn} do
      page = conn |> editor_conn() |> get(~p"/events") |> html_response(200) |> Floki.parse_document!()
      assert Floki.find(page, "#events") == []
      assert Floki.text(page) =~ "No events yet."
    end
  end

  describe "new event" do
    test "renders form", %{conn: conn} do
      conn =
        conn
        |> editor_conn()
        |> get(~p"/events/new")

      assert html_response(conn, 200) =~ "New event"
    end
  end

  test "staff can switch waiting list signup off and on for one event", %{conn: conn} do
    event = event_fixture()
    other_event = event_fixture()
    staff = editor_conn(conn)

    edit_page = html_response(get(staff, ~p"/events/#{event}/edit"), 200)
    document = Floki.parse_document!(edit_page)
    for {field, labels} <- [{"active", ["Yes", "No"]}, {"waitlist_enabled", ["Enabled", "Disabled"]}] do
      options = Floki.find(document, "#event_#{field} option")
      assert Enum.map(options, &Floki.text/1) == labels
      assert Floki.text(Floki.find(options, "option[selected]")) == hd(labels)
    end
    label = document |> Floki.find("label[for=event_waitlist_enabled]") |> Floki.text()
    assert String.trim(label) == "Waiting list signup"

    assert redirected_to(patch(staff, ~p"/events/#{event}", event: %{waitlist_enabled: "false"})) ==
             ~p"/events/#{event}"
    refute SeatyReservation.Events.get_event!(event.id).waitlist_enabled
    assert SeatyReservation.Events.get_event!(other_event.id).waitlist_enabled

    details = get(staff, ~p"/events/#{event}") |> html_response(200) |> Floki.parse_document!()
    statuses =
      for item <- Floki.find(details, "dl > div"), into: %{} do
        label = item |> Floki.find("dt") |> Floki.text() |> String.trim()
        value = item |> Floki.find("dd") |> Floki.text() |> String.trim()
        {label, value}
      end

    assert statuses["Status"] == "Active"
    assert statuses["Waiting list signup"] == "Disabled"

    assert redirected_to(patch(staff, ~p"/events/#{event}", event: %{waitlist_enabled: "true"})) ==
             ~p"/events/#{event}"
    assert SeatyReservation.Events.get_event!(event.id).waitlist_enabled
  end

  describe "create event" do
    setup [:create_production]

    test "redirects to show when data is valid", %{conn: conn, production: production} do
      create_attrs = Map.put(@create_attrs, :production_id, production.id)

      conn =
        conn
        |> editor_conn()
        |> post(~p"/events", event: create_attrs)

      assert %{id: id} = redirected_params(conn)
      assert redirected_to(conn) == ~p"/events/#{id}"

      conn = get(conn, ~p"/events/#{id}")
      assert html_response(conn, 200) =~ "Event"
    end

    test "renders errors when data is invalid", %{conn: conn} do
      conn =
        conn
        |> editor_conn()
        |> post(~p"/events", event: @invalid_attrs)

      assert html_response(conn, 200) =~ "New event"
    end
  end

  describe "edit event" do
    setup [:create_event]

    test "renders form for editing chosen event", %{conn: conn, event: event} do
      conn =
        conn
        |> editor_conn()
        |> get(~p"/events/#{event}/edit")

      page = html_response(conn, 200)
      assert page =~ "Edit event"
      document = Floki.parse_document!(page)
      assert [_] = Floki.find(document, "details button[data-method=delete][data-to='/events/#{event.id}']")
      assert Floki.attribute(document, "[data-method=delete]", "data-confirm") ==
               ["Delete this event and all its reservations? This cannot be undone."]
    end
  end

  describe "update event" do
    setup [:create_event]

    test "redirects when data is valid", %{conn: conn, event: event} do
      update_attrs = Map.put(@update_attrs, :production_id, event.production_id)

      conn =
        conn
        |> editor_conn()
        |> put(~p"/events/#{event}", event: update_attrs)

      assert redirected_to(conn) == ~p"/events/#{event}"

      conn = get(conn, ~p"/events/#{event}")
      assert html_response(conn, 200)
    end

    test "renders errors when data is invalid", %{conn: conn, event: event} do
      conn =
        conn
        |> editor_conn()
        |> put(~p"/events/#{event}", event: @invalid_attrs)

      assert html_response(conn, 200) =~ "Edit event"
    end
  end

  describe "delete event" do
    setup [:create_event]

    test "deletes chosen event", %{conn: conn, event: event} do
      conn =
        conn
        |> editor_conn()
        |> delete(~p"/events/#{event}")

      assert redirected_to(conn) == ~p"/events"

      assert_error_sent 404, fn ->
        get(conn, ~p"/events/#{event}")
      end
    end
  end

  defp create_event(_) do
    event = event_fixture()
    %{event: event}
  end

  defp create_production(_) do
    production = SeatyReservation.ProductionsFixtures.production_fixture()
    %{production: production}
  end
end
