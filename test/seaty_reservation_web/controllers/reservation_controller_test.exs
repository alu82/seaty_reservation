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
      assert [_] = Floki.find(document, "form[aria-label='Search reservations'] button[type=submit].bg-surface")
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
      assert Floki.attribute(page, "a[aria-label='Clear search']", "href") ==
               [~p"/reservations?#{%{event_id: first.id, todo: "1"}}"]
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
            {%{q: "Match"}, [high, tied, later_booking]},
            {%{todo: "1"}, [high, tied, later_booking]},
            {%{event_id: earlier.id, q: "Match", todo: "1"}, [high, tied]}
          ] do
        document =
          get(editor, ~p"/reservations?#{params}")
          |> html_response(200)
          |> Floki.parse_document!()

        assert Floki.attribute(document, "#reservations > li header dl a", "href") ==
                 Enum.map(expected, &~p"/reservations/#{&1}?token=#{&1.token}")
      end
    end

    test "searches names, codes, contacts, and both comments within the active event", %{conn: conn} do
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

      for query <- ["  MÜLLER ", booking.code, "anna@example.org", "near berger", "BY PHONE"] do
        doc =
          get(editor, ~p"/reservations?#{%{q: query}}")
          |> html_response(200)
          |> Floki.parse_document!()

        assert [row] = Floki.find(doc, "#reservations > li")
        assert Floki.text(row) =~ "Anna Müller"
        assert Floki.text(row) =~ booking.code
        assert Floki.text(row) =~ "Please seat us near Berger."
        assert Enum.map(Floki.find(row, "header dl dt"), &Floki.text/1) ==
                 ["Prio", "Reservation Number", "Name", "Seats"]

        assert [_] = Floki.find(row, "details:not([open]) > summary")
        assert Enum.map(Floki.find(row, "details dl:first-of-type dt"), &Floki.text/1) ==
                 ["Created on", "E-Mail"]
        assert Enum.map(Floki.find(row, "details dl:last-of-type dt"), &Floki.text/1) ==
                 ["Comment", "Internal Comment"]
        assert Floki.find(row, "details + a") != []
        assert Floki.text(row) =~ "Confirmed by phone.\nUse the side entrance."
        assert Floki.attribute(row, "header [role=img]", "aria-label") == ["Preferred row: 5"]
        assert Floki.attribute(row, "header rect.fill-blue-600", "data-row") == ["5"]
        assert Floki.text(row) =~ "anna@example.org"

        assert Floki.attribute(row, "a", "href") ==
                 [~p"/reservations/#{booking}?token=#{booking.token}", ~p"/reservations/#{booking}/edit?from_list=1&q=#{String.trim(query)}"]
      end

      all = get(editor, ~p"/reservations?q=Berger") |> html_response(200) |> Floki.parse_document!()
      assert length(Floki.find(all, "#reservations > li")) == 2

      params = %{event_id: second.id, q: "Berger"}
      filtered = get(editor, ~p"/reservations?#{params}") |> html_response(200) |> Floki.parse_document!()
      assert [row] = Floki.find(filtered, "#reservations > li")
      assert Floki.text(row) =~ "Ben"
      assert Floki.find(row, "header > div > div, header [role=img]") == []
      assert Enum.map(Floki.find(row, "header dl dt"), &Floki.text/1) ==
               ["Prio", "Reservation Number", "Name", "Seats"]

      assert Floki.text(Floki.find(all, "#reservation-result-count")) |> String.trim() == "2 reservations shown"
      assert Floki.text(Floki.find(filtered, "#reservation-result-count")) |> String.trim() == "1 reservation shown"
      controls = Floki.find(filtered, "button[data-reservation-details][aria-controls=reservations]")
      assert Floki.attribute(controls, "data-reservation-details") == ["open", "closed"]
      assert Floki.attribute(controls, "aria-label") == ["Expand all", "Collapse all"]
      assert Floki.attribute(controls, "title") == ["Expand all", "Collapse all"]
      assert Floki.attribute(filtered, "form[aria-label='Search reservations'] input[name=event_id]", "value") == [to_string(second.id)]
      assert Floki.attribute(filtered, "#reservation-search", "value") == ["Berger"]
      assert Floki.attribute(filtered, "nav[aria-label='Filter reservations by event'] a[aria-current=page]", "href") ==
               [~p"/reservations?#{params}"]

      assert [clear] = Floki.find(filtered, "a[aria-label='Clear search'][title='Clear search']")
      assert Floki.attribute(clear, "href") == [~p"/reservations?event_id=#{second.id}"]
      assert Floki.find(filtered, "a[href='/reservations_csv']") == []
      empty = get(editor, ~p"/reservations?q=no-match") |> html_response(200)
      assert empty =~ "No reservations match your search."
      assert Floki.find(Floki.parse_document!(empty), "button[data-reservation-details]") == []
    end

    test "readers see reservation details without an edit action", %{conn: conn} do
      booking = reservation_fixture()
      list = get(reader_conn(conn), ~p"/reservations") |> html_response(200) |> Floki.parse_document!()

      assert [row] = Floki.find(list, "#reservations > li")
      assert Floki.attribute(row, "a", "href") == [~p"/reservations/#{booking}?token=#{booking.token}"]
      assert Floki.text(row) =~ booking.contact
      assert Floki.text(Floki.find(row, "header > div > div")) =~ booking.preferred_row
      assert Floki.find(row, "header svg") == []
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
    assert german =~ "bei geöffneter Warteliste über das Formular für die gewünschte Anzahl eintragen"
    assert german =~ "Ihre bestehende Reservierungsnummer im Kommentarfeld"
    assert german =~ "wähle „Etwas spontan“"
    assert german =~ "bis zum 20.11.2027 um 16:00 Uhr Karten für mich reservieren"

    english = Gettext.with_locale(SeatyReservationWeb.Gettext, "en", fn ->
      html_response(get(conn, ~p"/reservations/new"), 200)
    end)

    assert english =~ "How long does my waiting-list entry stay active"
    assert english =~ "until 20 November 2027 at 16:00"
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

      assert Floki.text(Floki.find(document, "#event-select + p")) =~ "Darf nicht leer sein."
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
            "#reservation_seats + p",
            "#reservation_name + p",
            "#reservation_contact + p"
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

      assert html_response(conn, 200) =~ "Edit reservation"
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
