defmodule SeatyReservationWeb.ReservationControllerTest do
  use SeatyReservationWeb.ConnCase

  import SeatyReservation.ReservationsFixtures
  import SeatyReservation.EventsFixtures

  import Swoosh.TestAssertions

  @create_attrs %{
    "code" => "some code",
    "name" => "some name",
    "seats" => "2",
    "group" => "42",
    "comment" => "some comment",
    "prio" => "42",
    "contact" => "test@example.com",
    "preferred_row" => "some preferred_row"
  }
  @update_attrs %{
    "code" => "some updated code",
    "name" => "some updated name",
    "seats" => "3",
    "group" => "43",
    "comment" => "some updated comment",
    "prio" => "43",
    "contact" => "test@example.com",
    "preferred_row" => "some preferred_row"
  }
  @invalid_attrs %{
    "code" => "",
    "name" => "",
    "group" => "",
    "comment" => "",
    "prio" => "",
    "contact" => "",
    "preferred_row" => "",
    "seats" => ""
  }

  describe "CSV export" do
    test "exports an empty file for a production without reservations", %{conn: conn} do
      production = SeatyReservation.ProductionsFixtures.production_fixture()
      reservation_fixture()
      csv = conn |> reader_conn() |> get(~p"/reservations_csv?production_id=#{production}") |> response(200)
      assert csv == ""
    end

    test "returns 404 for an unknown production", %{conn: conn} do
      assert_error_sent 404, fn ->
        conn |> reader_conn() |> get(~p"/reservations_csv?production_id=999999")
      end
    end

    test "requires staff access for a scoped export", %{conn: conn} do
      production = SeatyReservation.ProductionsFixtures.production_fixture()
      path = ~p"/reservations_csv?production_id=#{production}"
      assert conn |> get(path) |> redirected_to() == ~p"/users/log_in"
      user = SeatyReservation.UsersFixtures.user_fixture()
      denied = conn |> log_in_user(user) |> get(path)
      assert redirected_to(denied) == ~p"/"
      assert Phoenix.Flash.get(denied.assigns.flash, :error) == "You are not authorized to do this."
    end

    test "omits access tokens and escapes spreadsheet formulas", %{conn: conn} do
      reservation = reservation_fixture(%{
        "name" => "=1+1",
        "contact" => "+1+1",
        "comment" => "-1+1",
        "preferred_row" => "@SUM(1)"
      })

      csv = conn |> editor_conn() |> get(~p"/reservations_csv") |> response(200)
      [row] = [csv] |> CSV.decode!(headers: true, separator: ?;) |> Enum.to_list()

      refute Map.has_key?(row, "token")
      refute csv =~ reservation.token
      assert row["name"] == "'=1+1"
      assert row["contact"] == "'+1+1"
      assert row["comment"] == "'-1+1"
      assert row["preferred_row"] == "'@SUM(1)"
      assert row["id"] == to_string(reservation.id)
      assert row["seats"] == "2"

      guest_page = get(build_conn(), ~p"/reservations/#{reservation.id}?token=#{reservation.token}")
      assert html_response(guest_page, 200) =~ reservation.code
    end

    test "preserves quotes, separators and multiline text", %{conn: conn} do
      comment = "Aisle; please\nGuest said \"thank you\""
      reservation_fixture(%{"comment" => comment})

      csv = conn |> editor_conn() |> get(~p"/reservations_csv") |> response(200)
      [row] = [csv] |> CSV.decode!(headers: true, separator: ?;) |> Enum.to_list()

      assert row["comment"] == comment
    end
  end

  describe "index" do
    test "lists all reservations", %{conn: conn} do
      conn =
        conn
        |> editor_conn()
        |> get(~p"/reservations")

      document = conn |> html_response(200) |> Floki.parse_document!()
      assert [heading] = Floki.find(document, "main header h1")
      assert heading |> Floki.text() |> String.trim() == "Reservations"
    end

    test "new reservation is the primary action and search is a utility control", %{conn: conn} do
      document =
        conn
        |> editor_conn()
        |> get(~p"/reservations")
        |> html_response(200)
        |> Floki.parse_document!()

      assert [link] = Floki.find(document, "main header a.bg-primary[href='/reservations/new']")
      assert String.trim(Floki.text(link)) == "New reservation"
      assert [] = Floki.find(link, "button")
      assert [_] = Floki.find(document, "button[data-reservation-search-toggle][type=button][aria-controls=reservation-search-panel][aria-expanded=false]")
      assert [search] = Floki.find(document, "#reservation-search-panel[hidden]")
      assert [_] = Floki.find(search, "label[for=reservation-search]")
      assert [_] = Floki.find(search, "input[type=search]")
      assert [_] = Floki.find(search, "button[type=button][aria-label='Clear search']")
      assert [] = Floki.find(search, "button[type=submit]")
      assert [_] = Floki.find(document, "button[name=todo][aria-pressed=false] .hero-flag")
      assert [_] = Floki.find(document, "button[aria-label='Clear search']")
      assert [filter] = Floki.find(document, "nav[aria-label='Filter reservations by event'] a[aria-current=page]")
      assert [classes] = Floki.attribute(filter, "class")
      assert classes =~ "aria-[current=page]:border-interactive"
      refute "bg-primary" in String.split(classes)
    end

    test "event tabs distinguish productions and carry the current filters", %{conn: conn} do
      {:ok, first_production} = SeatyReservation.Productions.create_production(%{name: "First play"})
      {:ok, second_production} = SeatyReservation.Productions.create_production(%{name: "Second play"})
      future = NaiveDateTime.utc_now() |> NaiveDateTime.add(86_400, :second) |> NaiveDateTime.truncate(:second)
      first = event_fixture(%{code: "A", production_id: first_production.id})
      second = event_fixture(%{code: "A", datetime: future, production_id: second_production.id})
      same_time = event_fixture(%{code: "A", datetime: future, production_id: first_production.id})
      duplicate = event_fixture(%{code: "A", datetime: future, production_id: first_production.id})
      filters = %{q: "Stage & aisle", todo: "1"}
      current = ~p"/reservations?#{Map.put(filters, :event_id, first.id)}"
      event_paths = for event <- [first, second, same_time, duplicate] do
        ~p"/reservations?#{Map.put(filters, :event_id, event.id)}"
      end

      page = get(reader_conn(conn), current) |> html_response(200) |> Floki.parse_document!()
      tabs = Floki.find(page, "main nav[aria-label='Filter reservations by event']")
      assert Floki.attribute(tabs, "a[aria-current=page]", "href") == [current]
      assert Floki.attribute(tabs, "a", "href") |> Enum.sort() ==
               Enum.sort([~p"/reservations?#{filters}" | event_paths])

      text = Enum.map(Floki.find(tabs, "a"), &Floki.text/1)
      assert Enum.uniq(text) == text
      assert Enum.any?(text, &(&1 =~ "A · 10.09.2023 21:17" && &1 =~ "First play"))
      assert Enum.any?(text, &(&1 =~ "Second play"))
      assert Floki.attribute(page, "#reservation-search", "value") == ["Stage & aisle"]
      assert Floki.attribute(page, "form[aria-label='Filter reservations by to-do status'] input[name=q]", "value") ==
               ["Stage & aisle"]
      assert [_] = Floki.find(page, "button[name=todo][aria-pressed=true] .hero-flag-solid")
    end

    test "orders by performance time and descending priority across filters", %{conn: conn} do
      later = event_fixture(%{code: "AAA", datetime: ~N[2026-12-05 20:00:00]})
      earlier = event_fixture(%{code: "ZZZ", datetime: ~N[2026-12-04 20:00:00]})
      later_booking = reservation_fixture(%{"event_id" => later.id, "comment" => "Match"})
      low = reservation_fixture(%{"event_id" => earlier.id, "comment" => ""})
      high = reservation_fixture(%{"event_id" => earlier.id, "comment" => "Match"})
      tied = reservation_fixture(%{"event_id" => earlier.id, "comment" => "Match"})

      for {reservation, priority} <- [{low, 100}, {high, 200}, {tied, 200}] do
        assert {:ok, _} = SeatyReservation.Reservations.update_reservation(reservation, %{prio: priority})
      end

      editor = editor_conn(conn)

      for {params, expected} <- [
            {%{}, [high, tied, low, later_booking]},
            {%{event_id: earlier.id}, [high, tied, low]},
            {%{q: "Match"}, [high, tied, low, later_booking]},
            {%{todo: "1"}, [high, tied, later_booking]},
            {%{event_id: earlier.id, q: "Match", todo: "1"}, [high, tied]}
          ] do
        document =
          get(editor, ~p"/reservations?#{params}")
          |> html_response(200)
          |> Floki.parse_document!()

        assert Floki.attribute(document, "#reservations > tbody > tr:first-child > td:nth-child(3) a", "href") ==
                 Enum.map(expected, &~p"/reservations/#{&1}?token=#{&1.token}")
      end
    end

    test "renders searchable fields and preserves the query within the active event", %{conn: conn} do
      first = event_fixture(%{code: "MAT"})
      second = event_fixture(%{code: "EVE"})

      booking =
        reservation_fixture(%{
          "event_id" => first.id,
          "name" => "Anna Müller",
          "contact" => "anna@example.org",
          "comment" => "Please seat us near Berger.",
          "preferred_row" => "5"
        })

      {:ok, _} =
        SeatyReservation.Reservations.update_reservation(booking, %{internal_comment: "Confirmed by phone.\nUse the side entrance."})

      reservation_fixture(%{"event_id" => second.id, "name" => "Ben", "comment" => "With Berger", "preferred_row" => ""})
      editor = editor_conn(conn)

      for query <- ["  MÜLLER ", "no-match"] do
        doc =
          get(editor, ~p"/reservations?#{%{q: query}}")
          |> html_response(200)
          |> Floki.parse_document!()

        assert [row, details] = Floki.find(doc, "#reservation-#{booking.id} > tr")
        assert Floki.attribute(doc, "#reservation-search", "value") == [String.trim(query)]
        assert length(Floki.find(doc, "#reservations > tbody")) == 2
        fields = Floki.find([row, details], "[data-reservation-search-field]")
        assert Enum.map(fields, &Floki.text/1) ==
                 [booking.code, "Anna Müller", "anna@example.org", "Please seat us near Berger.",
                  "Confirmed by phone.\nUse the side entrance."]
        assert Floki.text(row) =~ "Anna Müller"
        assert Floki.text(row) =~ booking.code
        refute Floki.text(row) =~ "Please seat us near Berger."
        assert Floki.text(details) =~ "Please seat us near Berger."
        assert Floki.text(details) =~ "Confirmed by phone.\nUse the side entrance."
        assert Floki.text(details) =~ "anna@example.org"
        assert Floki.attribute(row, "[role=img]", "aria-label") == ["Preferred row: 5"]
        assert Floki.attribute(row, "rect.fill-interactive", "data-row") == ["5"]

        assert Floki.attribute(row, "a:not([role=menuitem])", "href") ==
                 [~p"/reservations/#{booking}?token=#{booking.token}"]
        assert Floki.attribute(details, "a", "href") ==
                 [~p"/reservations?#{%{event_id: first.id, q: String.trim(query)}}"]
        assert Floki.attribute(row, "[role=menu] a[href*='/edit']", "href") ==
                 [~p"/reservations/#{booking}/edit?from_list=1&q=#{String.trim(query)}"]
      end

      all = get(editor, ~p"/reservations?q=Berger") |> html_response(200) |> Floki.parse_document!()
      assert length(Floki.find(all, "#reservations > tbody")) == 2

      params = %{event_id: second.id, q: "Berger"}
      filtered = get(editor, ~p"/reservations?#{params}") |> html_response(200) |> Floki.parse_document!()
      assert [row] = Floki.find(filtered, "#reservations > tbody > tr:first-child")
      assert Floki.text(row) =~ "Ben"
      assert Floki.find(row, "[aria-label^='Preferred row']") == []
      refute Floki.text(row) =~ second.code <> " ·"
      assert [event_link] = Floki.find(filtered, "#reservations > tbody > tr[hidden] dl a")
      assert Floki.text(event_link) =~ second.code <> " ·"
      assert Floki.attribute(event_link, "href") == [~p"/reservations?#{params}"]

      assert Floki.text(Floki.find(all, "#reservation-result-count")) |> String.trim() == "2 reservations"
      assert Floki.text(Floki.find(filtered, "#reservation-result-count")) |> String.trim() == "1 reservation"
      controls = Floki.find(filtered, "button[data-table-details][aria-controls=reservations]")
      assert Floki.attribute(controls, "data-table-details") == ["open", "closed"]
      assert Floki.attribute(controls, "aria-label") == ["Expand all", "Collapse all"]
      assert Floki.attribute(controls, "title") == ["Expand all", "Collapse all"]
      assert Floki.attribute(filtered, "#reservation-search", "value") == ["Berger"]
      assert Floki.attribute(filtered, "nav[aria-label='Filter reservations by event'] a[aria-current=page]", "href") ==
               [~p"/reservations?#{params}"]

      assert Floki.find(filtered, "a[href='/reservations_csv']") == []
      assert [empty] = Floki.find(filtered, "#reservation-search-empty[hidden]")
      assert Floki.text(empty) =~ "No reservations match your search."
    end

    test "renders one accessible table with the summary and detail fields for both layouts", %{conn: conn} do
      first = event_fixture(%{code: "MAT", datetime: ~N[2025-10-11 15:00:00]})
      second = event_fixture(%{code: "MAT", datetime: ~N[2025-10-11 15:00:00]})
      bookings = [
        reservation_fixture(%{"event_id" => first.id, "seats" => 1}),
        reservation_fixture(%{"event_id" => second.id, "seats" => 2})
      ]

      list = get(editor_conn(conn), ~p"/reservations") |> html_response(200) |> Floki.parse_document!()

      assert [_] = Floki.find(list, "#reservations[role=table] > thead[role=rowgroup] > tr[role=row]")
      assert Enum.map(Floki.find(list, "#reservations th"), &(&1 |> Floki.text() |> String.trim())) ==
               ["Details", "Priority", "Reservation code", "Name", "Seats", "Flags", "Actions"]
      assert length(Floki.find(list, "#reservations th.text-right")) == 3

      for booking <- bookings do
        assert [row, details] = Floki.find(list, "#reservation-#{booking.id} > tr")
        id = "reservation-#{booking.id}-details"
        assert [toggle] = Floki.find(row, "button[data-table-expand][aria-expanded=false][aria-controls='#{id}']")
        assert Floki.attribute(toggle, "aria-label") == ["Details for reservation #{booking.code}"]
        assert Floki.attribute(row, "role") == ["row"]
        assert [_] = Floki.find(row, "td[data-table-disclosure][role=cell]")
        assert [_] = Floki.find(row, "td[data-table-actions][role=cell] button[data-row-actions-trigger]")
        assert Floki.text(Floki.find(row, "td.reservation-seats span[aria-hidden=true]")) ==
                 if(booking.seats == 1, do: "seat", else: "seats")

        assert Floki.attribute(details, "id") == [id]
        assert [_] = Floki.find(list, "tr##{id}[hidden].bg-surface-muted > td[colspan=7]")
        assert [_] = Floki.find(details, ".reservation-detail-flags[aria-label=Flags] + dl.grid-cols-2")
        assert Enum.map(Floki.find(details, "dt"), &Floki.text/1) ==
                 ["Priority", "Created on", "Email", "Comment", "Internal comment", "Event"]

        assert Enum.map(Floki.find(details, "dl > .col-span-2 dt"), &Floki.text/1) ==
                 ["Email", "Comment", "Internal comment", "Event"]

        assert Floki.text(Floki.find(details, ~s(div[class~="sm:hidden"] dd))) |> String.trim() ==
                 to_string(booking.prio)
        assert Floki.text(Floki.find(row, "td.reservation-name")) |> String.trim() == booking.name
        assert Floki.text(details) =~ "MAT · 11.10.2025 15:00"
        assert Floki.text(details) =~ "Event #{booking.event_id}"
        assert Floki.attribute(details, "a[href^='/reservations?event_id=']", "href") ==
                 [~p"/reservations?event_id=#{booking.event_id}"]
        assert [_] = Floki.find(row, "a[href='/reservations/#{booking.id}/edit?from_list=1']")
      end
    end

    test "readers see reservation details without an edit action", %{conn: conn} do
      booking = reservation_fixture()
      list = get(reader_conn(conn), ~p"/reservations?event_id=#{booking.event_id}") |> html_response(200) |> Floki.parse_document!()

      assert [row, details] = Floki.find(list, "#reservation-#{booking.id} > tr")
      assert Floki.attribute(row, "a:not([role=menuitem])", "href") == [~p"/reservations/#{booking}?token=#{booking.token}"]
      assert Floki.text(details) =~ booking.contact
      assert Floki.text(Floki.find(row, "td:nth-child(6)")) =~ booking.preferred_row
      assert Floki.find(row, "button[name=status], [aria-label^='Preferred row']") == []
      assert Floki.attribute(row, "[role=menu] a", "href") ==
               [~p"/reservations/#{booking}?token=#{booking.token}"]
      assert Floki.find(row, "[role=menu] button, [role=menu] [role=separator]") == []
    end

    test "reservation menus offer editing and confirmed cancellation for eligible bookings", %{conn: conn} do
      event = event_fixture()
      active = reservation_fixture(%{"event_id" => event.id, "name" => "Active guest"})
      cancelled = reservation_fixture(%{"event_id" => event.id, "name" => "Cancelled guest"})
      {:ok, _} = SeatyReservation.Reservations.update_reservation(cancelled, %{seats: 0})

      query = %{event_id: event.id, q: "guest"}
      list_params = Map.put(query, :from_list, "1")
      document =
        get(editor_conn(conn), ~p"/reservations?#{query}")
        |> html_response(200)
        |> Floki.parse_document!()

      for {booking, cancellable} <- [{active, true}, {cancelled, false}] do
        menu_id = "reservation-#{booking.id}-actions"
        assert [row] = Floki.find(document, "#reservation-#{booking.id}-summary")
        assert Floki.attribute(row, "[role=menu] a[href*='/edit']", "href") ==
                 [~p"/reservations/#{booking}/edit?#{list_params}"]
        assert [_] = Floki.find(row, "button[popovertarget='#{menu_id}'][aria-haspopup=menu][aria-expanded=false]")
        assert [_] = Floki.find(row, "##{menu_id}[popover=auto]")
        assert Floki.find(row, "td:last-child > div > a, button[data-method=delete]") == []
        assert (Floki.find(row, "[role=menu] [role=separator]") != []) == cancellable

        cancel = Floki.find(row, "[role=menu] button.text-danger[data-method=patch]")
        if cancellable do
          assert [_] = cancel
          assert Floki.attribute(cancel, "data-to") == [~p"/reservations/#{booking}/cancel?#{list_params}"]
          assert Floki.attribute(cancel, "data-confirm") == ["Cancel Reservation: Are you sure?"]
        else
          assert cancel == []
        end
      end

      reader = reader_conn(conn)
      assert redirected_to(patch(reader, ~p"/reservations/#{active}/cancel")) == "/"
      assert redirected_to(delete(reader, ~p"/reservations/#{active}")) == "/"
    end
  end

  describe "new reservation" do
    test "hides the navigation and login link from guests", %{conn: conn} do
      document = conn |> get(~p"/") |> html_response(200) |> Floki.parse_document!()

      assert Floki.find(document, "body > ul") == []
      assert Floki.find(document, "a[href='/users/log_in']") == []
    end

    test "renders form", %{conn: conn} do
      conn = get(conn, ~p"/reservations/new")
      html = html_response(conn, 200)
      assert html =~ "Neue Reservierung anlegen"
      document = Floki.parse_document!(html)

      for selector <- [
            "#event-select",
            "#reservation_seats",
            "#reservation_name",
            "#reservation_contact"
          ] do
        assert Floki.attribute(document, selector, "required") != []
      end
    end
  end

  test "explains the waiting list and gives a guest example in both languages", %{conn: conn} do
    german = html_response(get(conn, ~p"/reservations/new"), 200)
    assert german =~ ~s(<html lang="de")
    assert german =~ "bei geöffneter Warteliste über das Formular für die gewünschte Anzahl eintragen"
    assert german =~ "Ihre bestehende Reservierungsnummer im Kommentarfeld"
    assert german =~ "wähle „Etwas spontan“"
    assert german =~ "bis zum 20.11.2027 um 16:00 Uhr Karten für mich reservieren"

    english = Gettext.with_locale(SeatyReservationWeb.Gettext, "en", fn ->
      html_response(get(conn, ~p"/reservations/new"), 200)
    end)

    assert english =~ "How long does my waiting-list entry stay active"
    assert english =~ "until 20 November 2027 at 16:00"
    assert english =~ ~s(<html lang="en")
    assert english =~ "Make a reservation"
    assert english =~ "Frequently asked questions"
    assert english =~ "Privacy policy"
  end

  describe "create reservation" do
    test "redirects to show when data is valid", %{conn: conn} do
      event = event_fixture()

      attrs =
        @create_attrs
        |> Map.put("event_id", Integer.to_string(event.id))

      conn = post(conn, ~p"/reservations", reservation: attrs)

      redirected = redirected_to(conn)
      assert redirected =~ "/reservations/"
      assert redirected =~ "token="

      conn = get(conn, redirected)
      assert html_response(conn, 200) =~ "Reservation"

      {:email, email} = assert_email_sent()
      assert email.subject =~ "Reservierungsnummer"
      refute email.subject =~ "storniert"
      assert email.to == [{"some name", "test@example.com"}]
    end

    test "renders required field errors when no event is selected", %{conn: conn} do
      conn = post(conn, ~p"/reservations", reservation: @invalid_attrs)
      html = html_response(conn, 200)
      document = Floki.parse_document!(html)

      assert Floki.text(Floki.find(document, "#event-select-errors")) =~ "Darf nicht leer sein."
      assert html =~ "Ein Fehler ist aufgetreten."
    end

    test "renders required field errors when an event is selected", %{conn: conn} do
      event =
        event_fixture(%{datetime: NaiveDateTime.add(NaiveDateTime.utc_now(), 86_400, :second)})
      attrs = Map.put(@invalid_attrs, "event_id", Integer.to_string(event.id))

      conn = post(conn, ~p"/reservations", reservation: attrs)
      html = html_response(conn, 200)
      document = Floki.parse_document!(html)

      for selector <- [
            "#reservation_seats-errors",
            "#reservation_name-errors",
            "#reservation_contact-errors"
          ] do
        assert Floki.text(Floki.find(document, selector)) =~ "Darf nicht leer sein."
      end
    end
  end

  describe "edit reservation" do
    setup [:create_reservation]

    test "renders form for editing chosen reservation", %{conn: conn, reservation: reservation} do
      conn =
        conn
        |> editor_conn()
        |> get(~p"/reservations/#{reservation}/edit")

      page = html_response(conn, 200)
      assert page =~ "Edit reservation"
      document = Floki.parse_document!(page)
      assert [_] = Floki.find(document, "details button[data-method=delete][data-to='/reservations/#{reservation.id}']")
      assert Floki.attribute(document, "[data-method=delete]", "data-confirm") == ["Delete Reservation: Are you sure?"]
    end
  end

  describe "update reservation" do
    setup [:create_reservation]

    test "redirects when data is valid", %{conn: conn, reservation: reservation} do
      attrs =
        @update_attrs
        |> Map.put("event_id", Integer.to_string(reservation.event_id))

      conn =
        conn
        |> editor_conn()
        |> put(~p"/reservations/#{reservation}", reservation: attrs)

      assert redirected_to(conn) == ~p"/reservations/?event_id=#{reservation.event_id}"

      conn = get(conn, ~p"/reservations/#{reservation}?token=#{reservation.token}")
      assert html_response(conn, 200) =~ "some updated code"
    end

    test "renders errors when data is invalid", %{conn: conn, reservation: reservation} do
      attrs =
        @invalid_attrs
        |> Map.put("event_id", Integer.to_string(reservation.event_id))

      conn =
        conn
        |> editor_conn()
        |> put(~p"/reservations/#{reservation}", reservation: attrs)

      assert html_response(conn, 200) =~ "Edit reservation"
    end
  end

  describe "delete reservation" do
    setup [:create_reservation]

    test "deletes chosen reservation", %{conn: conn, reservation: reservation} do
      conn =
        conn
        |> editor_conn()
        |> delete(~p"/reservations/#{reservation}")

      assert redirected_to(conn) == ~p"/reservations"

      assert_error_sent 404, fn ->
        get(conn, ~p"/reservations/#{reservation}?token=#{reservation.token}")
      end
    end
  end

  describe "cancel reservation" do
    setup [:create_reservation]

    test "cancels reservation and sends cancellation email", %{
      conn: conn,
      reservation: reservation
    } do
      conn =
        conn
        |> editor_conn()
        |> patch(~p"/reservations/#{reservation}/cancel")

      assert redirected_to(conn) == ~p"/reservations/#{reservation}/edit"

      conn = get(conn, redirected_to(conn))
      assert html_response(conn, 200) =~ "cancelled successfully and cancellation email sent"

      {:email, email} = assert_email_sent()
      assert email.subject =~ "Reservierung storniert"
      assert email.subject =~ to_string(reservation.code)
      assert email.to == [{reservation.name, reservation.contact}]
    end
  end

  defp create_reservation(_) do
    reservation = reservation_fixture()
    %{reservation: reservation}
  end
end
