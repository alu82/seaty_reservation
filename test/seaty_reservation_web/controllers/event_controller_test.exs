defmodule SeatyReservationWeb.EventControllerTest do
  use SeatyReservationWeb.ConnCase

  import SeatyReservation.EventsFixtures
  import SeatyReservation.ReservationsFixtures

  @create_attrs %{active: true, datetime: ~N[2023-09-10 21:17:00], total_seats: 42, code: "TEST"}
  @update_attrs %{active: false, datetime: ~N[2023-09-11 21:17:00], total_seats: 43}
  @invalid_attrs %{active: nil, datetime: nil, total_seats: nil, production_id: nil}

  describe "index" do
    test "lists all events", %{conn: conn} do
      event = event_fixture(%{code: "ON"})
      event_fixture(%{code: "OFF", waitlist_enabled: false})
      reservation_fixture(%{"event_id" => event.id, "seats" => "3"})
      reservation_fixture(%{"event_id" => event.id, "seats" => "2"})

      conn =
        conn
        |> editor_conn()
        |> get(~p"/events")

      page = html_response(conn, 200)
      document = Floki.parse_document!(page)
      assert [heading] = Floki.find(document, "main header h1")
      assert heading |> Floki.text() |> String.trim() == "Events"
      headers = Enum.map(Floki.find(document, "thead th"), &(&1 |> Floki.text() |> String.trim()))
      refute page =~ "Total reserved seats"

      event_details =
        for row <- Floki.find(document, "#events tr"), into: %{} do
          cells = Enum.map(Floki.find(row, "td"), &(&1 |> Floki.text() |> String.trim()))
          columns = Map.new(Enum.zip(headers, cells))
          {columns["Code"], {columns["Waiting list"], columns["Reserved seats"]}}
        end

      assert %{"ON" => {"Yes", "5"}, "OFF" => {"No", "0"}} = event_details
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
      assert Floki.attribute(page, "#events tr td:first-child a", "href") == [~p"/events/#{shown}"]
      assert Floki.find(page, "a[href='/events/new']") == []

      all = get(reader, ~p"/events") |> html_response(200) |> Floki.parse_document!()
      assert Floki.attribute(all, "main nav a[aria-current=page]", "href") == [~p"/events"]
      assert Floki.attribute(all, "#events tr td:first-child a", "href") |> Enum.sort() ==
               Enum.sort([~p"/events/#{shown}", ~p"/events/#{hidden}"])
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
    for field <- ["active", "waitlist_enabled"] do
      options = Floki.find(document, "#event_#{field} option")
      assert Enum.map(options, &Floki.text/1) == ["Yes", "No"]
      assert Floki.text(Floki.find(options, "option[selected]")) == "Yes"
    end
    label = document |> Floki.find("label[for=event_waitlist_enabled]") |> Floki.text()
    assert String.trim(label) == "Waiting list"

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

    assert statuses["Active"] == "Yes"
    assert statuses["Waiting list"] == "No"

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

      assert html_response(conn, 200) =~ "Edit event"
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
