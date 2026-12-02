defmodule SeatyReservationWeb.ProductionControllerTest do
  use SeatyReservationWeb.ConnCase

  import SeatyReservation.EventsFixtures
  import SeatyReservation.ProductionsFixtures
  import SeatyReservation.ReservationsFixtures

  @create_attrs %{name: "Test Production"}
  @update_attrs %{name: "Updated Production"}
  @invalid_attrs %{name: nil}

  describe "index" do
    test "lists all productions", %{conn: conn} do
      conn =
        conn
        |> editor_conn()
        |> get(~p"/productions")

      document = conn |> html_response(200) |> Floki.parse_document!()
      assert [heading] = Floki.find(document, "main header h1")
      assert heading |> Floki.text() |> String.trim() == "Productions"
      assert [_] = Floki.find(document, "html[lang=en] body > nav + header.bg-primary + main")
      assert [_] = Floki.find(document, "body > header a[href='/'] img[src='/images/logo.svg']")

      assert Floki.find(document, "body > nav > ul > li > a") |> Floki.attribute("href") ==
               ["/productions", "/events", "/reservations", "/users/settings", "/users/log_out"]
    end

    test "shows event counts and offers scoped events and authorized actions", %{conn: conn} do
      production = production_fixture()
      {:ok, empty} = SeatyReservation.Productions.create_production(%{name: "No performances"})
      event_fixture(%{production_id: production.id})
      event_fixture(%{production_id: production.id})
      event_fixture()
      path = ~p"/productions/#{production}"
      events_path = ~p"/events?production_id=#{production}"

      for {staff, editable} <- [{reader_conn(conn), false}, {editor_conn(conn), true}] do
        document = staff |> get(~p"/productions") |> html_response(200) |> Floki.parse_document!()
        assert [entity] = Floki.find(document, "#productions a.text-interactive[href='#{path}']")
        assert String.trim(Floki.text(entity)) == production.name
        assert [row] = Floki.find(document, "#productions tr:has(a[href='#{path}'])")
        assert Floki.text(Floki.find(row, "td.tabular-nums")) |> String.trim() == "2"
        assert [_] = Floki.find(row, "[role=menu] a[href='#{events_path}']")
        assert [empty_row] = Floki.find(document, "#productions tr:has(a[href='/productions/#{empty.id}'])")
        assert Floki.text(Floki.find(empty_row, "td.tabular-nums")) |> String.trim() == "0"

        assert Floki.find(document, "main header a[href='/productions/new'].bg-primary button") == []
        assert (Floki.find(document, "main header a[href='/productions/new'].bg-primary") != []) == editable
        assert (Floki.find(row, "[role=menu] a[href='#{path}/edit']") != []) == editable

        assert [_] = Floki.find(row, "button[popovertarget='production-#{production.id}-actions'] .hero-ellipsis-horizontal")
        assert Floki.find(row, "td:last-child > div > a, button[data-method=delete]") == []
      end
    end
  end

  describe "new production" do
    test "renders form", %{conn: conn} do
      conn =
        conn
        |> editor_conn()
        |> get(~p"/productions/new")

      assert html_response(conn, 200) =~ "New production"
    end
  end

  describe "show production" do
    setup [:create_production]

    test "chart modes share the range and current seats, with explicit retrospective labels", %{conn: conn, production: production} do
      event = event_fixture(%{production_id: production.id})
      reservation = reservation_fixture(%{"event_id" => event.id, "seats" => "3"})
      reservation
      |> Ecto.Changeset.change(inserted_at: ~N[2026-10-07 12:00:00])
      |> SeatyReservation.Repo.update!()
      reservation_fixture(%{"name" => "Unrelated guest", "seats" => "9"})
      reader = reader_conn(conn)

      for {mode, label, shape} <- [{"cumulative", "Cumulative", "polyline"}, {"weekly", "Weekly", "rect"}] do
        page = reader |> get(~p"/productions/#{production}?activity=#{mode}") |> html_response(200)
        document = Floki.parse_document!(page)
        assert page =~ "Retrospective analysis of currently reserved seats grouped by reservation creation date."
        assert [_] = Floki.find(document, "nav[aria-label='Reservation activity presentation'] a[aria-current=page][href='/productions/#{production.id}?activity=#{mode}']")
        caption = document |> Floki.find("figure[aria-label]") |> Floki.attribute("aria-label") |> hd()
        assert caption =~ "#{label} currently reserved seats"
        refute Floki.text(Floki.find(document, "figure > div[aria-hidden=true]")) =~ "Week of"
        assert page =~ "2026-10-05"
        assert Floki.find(document, "#activity-chart-caption") == []
        assert Floki.text(Floki.find(document, "#production-reservation-metrics dt")) =~ "Average group size"
        assert [_] = Floki.find(document, "svg #{shape}")
        expected_axis = if mode == "cumulative", do: ["42", "21.0", "0"], else: ["3", "1.5", "0"]
        assert document |> Floki.find("figure[aria-label] > div.flex > div[aria-hidden=true] > span") |> Enum.map(&Floki.text/1) ==
                 expected_axis
        assert document |> Floki.find("#production-weekly-values td.tabular-nums.text-right") |> Enum.map(&Floki.text/1) == ["3", "3"]
        assert Floki.find(document, "a[href='/productions/#{production.id}/edit']") == []
        refute page =~ "Unrelated guest"
      end

      document = conn |> editor_conn() |> get(~p"/productions/#{production}?activity=invalid") |> html_response(200) |> Floki.parse_document!()
      assert [_] = Floki.find(document, "nav[aria-label='Reservation activity presentation'] a[aria-current=page][href$='activity=cumulative']")
      assert [_] = Floki.find(document, "a[href='/productions/#{production.id}/edit']")
    end

    test "analytics require staff authentication", %{conn: conn, production: production} do
      assert conn |> get(~p"/productions/#{production}") |> redirected_to() == ~p"/users/log_in"
    end

    test "summarizes events with the production's total reserved seats", %{conn: conn, production: production} do
      first = event_fixture(%{production_id: production.id, code: "FIRST"})
      second = event_fixture(%{production_id: production.id, code: "SECOND"})
      reservation_fixture(%{"event_id" => first.id, "seats" => "2"})
      reservation_fixture(%{"event_id" => first.id, "seats" => "3"})
      reservation_fixture(%{"event_id" => second.id, "seats" => "4"})
      reservation_fixture(%{"seats" => "7"})

      page = conn |> reader_conn() |> get(~p"/productions/#{production}") |> html_response(200)
      document = Floki.parse_document!(page)

      assert [events] = Floki.find(document, "section[aria-labelledby='production-overview-heading']")
      assert Floki.find(events, "dt") |> Enum.map(&Floki.text/1) ==
               ["Events", "Reserved seats", "Occupancy", "Remaining capacity"]
      assert Floki.find(events, "dd") |> Enum.map(&Floki.text/1) == ["2", "9", "10.7%", "75"]
      assert Floki.text(Floki.find(document, "main h1")) |> String.trim() == production.name
      assert [_] = Floki.find(events, "a[href='/events?production_id=#{production.id}']")
      assert Floki.find(events, "table") == []
    end

    test "exports reservations only across the current production’s events", %{conn: conn, production: production} do
      event = event_fixture(%{production_id: production.id})
      reservation_fixture(%{"event_id" => event.id, "name" => "This production guest"})
      reservation_fixture(%{"name" => "Other production guest"})
      second_event = event_fixture(%{production_id: production.id})
      reservation_fixture(%{"event_id" => second_event.id, "name" => "Second event guest"})
      reader = reader_conn(conn)

      page = reader |> get(~p"/productions/#{production}") |> html_response(200)
      document = Floki.parse_document!(page)
      assert [section] =
               Floki.find(document, "section[aria-labelledby='production-reports-heading']")

      assert Floki.find(section, "#production-reports-heading") |> Floki.text() |> String.trim() ==
               "Reports"
      assert [link] = Floki.find(section, "a[href='/reservations_csv?production_id=#{production.id}']")
      assert Floki.find(document, "a[href='/reservations_csv?production_id=#{production.id}']") == [link]
      assert String.trim(Floki.text(link)) == "Export all reservations for this production"
      assert [path] = Floki.attribute(link, "href")

      download = get(reader, path)
      assert [content_type] = get_resp_header(download, "content-type")
      assert content_type =~ "text/csv"
      assert get_resp_header(download, "content-disposition") == [~s(attachment; filename="reservations.csv")]

      csv = response(download, 200)
      assert csv =~ "This production guest"
      assert csv =~ "Second event guest"
      refute csv =~ "Other production guest"
    end
  end

  describe "create production" do
    test "redirects to show when data is valid", %{conn: conn} do
      conn =
        conn
        |> editor_conn()
        |> post(~p"/productions", production: @create_attrs)

      assert %{id: id} = redirected_params(conn)
      assert redirected_to(conn) == ~p"/productions/#{id}"

      conn = get(conn, ~p"/productions/#{id}")
      page = html_response(conn, 200)
      assert page =~ "Test Production"
      document = Floki.parse_document!(page)
      assert Floki.find(document, "#production-overview dd") |> Enum.map(&Floki.text/1) ==
               ["0", "0", "0.0%", "0"]
      assert page =~ "No dated active reservations to display."
    end

    test "renders errors when data is invalid", %{conn: conn} do
      conn =
        conn
        |> editor_conn()
        |> post(~p"/productions", production: @invalid_attrs)

      assert html_response(conn, 200) =~ "New production"
    end
  end

  describe "edit production" do
    setup [:create_production]

    test "renders form for editing chosen production", %{conn: conn, production: production} do
      conn =
        conn
        |> editor_conn()
        |> get(~p"/productions/#{production}/edit")

      page = html_response(conn, 200)
      assert page =~ "Edit production"
      document = Floki.parse_document!(page)
      path = ~p"/productions/#{production}"
      assert [delete] = Floki.find(document, "details button[data-method=delete][data-to='#{path}']")
      assert Floki.attribute(delete, "type") == ["button"]
      assert Floki.attribute(delete, "data-confirm") ==
               ["Delete this production and all its events and reservations? This cannot be undone."]
      assert [token] = Floki.attribute(delete, "data-csrf")
      refute token == ""
    end
  end

  describe "update production" do
    setup [:create_production]

    test "redirects when data is valid", %{conn: conn, production: production} do
      conn =
        conn
        |> editor_conn()
        |> put(~p"/productions/#{production}", production: @update_attrs)

      assert redirected_to(conn) == ~p"/productions/#{production}"

      conn = get(conn, ~p"/productions/#{production}")
      assert html_response(conn, 200)
    end

    test "renders errors when data is invalid", %{conn: conn, production: production} do
      conn =
        conn
        |> editor_conn()
        |> put(~p"/productions/#{production}", production: @invalid_attrs)

      assert html_response(conn, 200) =~ "Edit production"
    end
  end

  describe "delete production" do
    setup [:create_production]

    test "deletes chosen production", %{conn: conn, production: production} do
      conn =
        conn
        |> editor_conn()
        |> delete(~p"/productions/#{production}")

      assert redirected_to(conn) == ~p"/productions"

      assert_error_sent 404, fn ->
        get(conn, ~p"/productions/#{production}")
      end
    end
  end

  defp create_production(_) do
    production = production_fixture()
    %{production: production}
  end
end
