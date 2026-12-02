defmodule SeatyReservationWeb.WaitlistControllerTest do
  use SeatyReservationWeb.ConnCase
  import SeatyReservation.EventsFixtures
  import SeatyReservation.ReservationsFixtures
  import Swoosh.TestAssertions
  alias SeatyReservation.Reservations

  test "guest joins, reader cannot promote, editor creates the booking and sends its private link", %{conn: conn} do
    event = event_fixture(%{datetime: ~N[2099-05-02 19:00:00], total_seats: 5})
    original = reservation_fixture(%{"event_id" => event.id, "seats" => "4"})
    comment = "Please seat us near the aisle.\nOne guest uses a walking aid."
    attrs = %{
      event_id: event.id,
      name: "Queue guest",
      seats: 3,
      contact: "party@example.org",
      notice_minutes: 30,
      comment: comment,
      balcony_ok: "true"
    }
    assert redirected_to(post(conn, ~p"/reservations", intent: "waitlist", reservation: attrs)) == ~p"/reservations/new"
    [entry] = Reservations.waiting_list(event.id)
    assert entry.balcony_ok
    {:email, receipt} = assert_email_sent()
    assert receipt.subject == "Wartelisteneintrag bestätigt"
    assert receipt.text_body == """
           Sehr geehrte/r Queue guest,

           Sie stehen mit 3 Plätzen für die Vorstellung am 02.05.2099 um 19:00 Uhr auf unserer Warteliste.

           Sollten Ihnen bis zum 02.05.2099 Plätze zugeteilt werden können, erhalten Sie automatisch eine Reservierungsbestätigung.

           Sollten Sie die Plätze nicht mehr benötigen, bitten wir um eine kurze Mitteilung an kartenreservierung@suedtiroler-volksbuehne.de.

           Herzlichen Gruß,
           Alexander Ludwig im Namen der Südtiroler Volksbühne München e.V.
           """ |> String.trim_trailing()
    refute receipt.text_body =~ "/waiting-list/"
    assert {:ok, _} = Reservations.update_reservation(original, %{seats: 1})

    path = ~p"/events/#{event}/waiting-list/#{entry.id}/promote"
    assert redirected_to(post(reader_conn(conn), path)) == ~p"/"
    staff = editor_conn(conn)
    page = html_response(get(staff, ~p"/events/#{event}"), 200)
    assert page =~ path
    assert page =~ comment
    table = Floki.parse_document!(page)
    assert "Balcony" in Enum.map(Floki.find(table, "th"), &(&1 |> Floki.text() |> String.trim()))
    assert table |> Floki.find("#waiting-list td") |> Enum.any?(&(String.trim(Floki.text(&1)) == "Yes"))
    assert redirected_to(post(staff, path)) == ~p"/events/#{event}"
    {:email, confirmation} = assert_email_sent()
    assert confirmation.html_body =~ "?token="
    assert Enum.any?(Reservations.get_reservations_by_event(event.id), fn reservation ->
             reservation.comment == comment and reservation.follow_up_status == :open and
               reservation.internal_comment == "Guest accepts balcony seating."
           end)
    assert Reservations.waiting_list(event.id) == []
  end

  test "the event dropdown labels performances available only through the waiting list", %{conn: conn} do
    datetime = ~N[2099-05-02 19:00:00]
    full = event_fixture(%{datetime: datetime, total_seats: 5})
    available = event_fixture(%{datetime: datetime, total_seats: 2})
    queued = event_fixture(%{datetime: datetime, total_seats: 4})
    inactive = event_fixture(%{datetime: datetime, total_seats: 0, active: false})
    soon = NaiveDateTime.from_erl!(:calendar.local_time()) |> NaiveDateTime.add(15, :minute)
    closed = event_fixture(%{datetime: soon, total_seats: 2})

    reservation_fixture(%{"event_id" => full.id, "seats" => "5"})
    reservation_fixture(%{"event_id" => closed.id, "seats" => "2"})
    reservation_fixture(%{"event_id" => queued.id, "seats" => "2"})

    assert {:ok, _} = Reservations.join_waitlist(%{
      event_id: queued.id,
      name: "Queue guest",
      seats: 3,
      contact: "party@example.org",
      notice_minutes: 30
    })

    page = conn |> get(~p"/reservations/new") |> html_response(200) |> Floki.parse_document!()
    option = fn event ->
      page |> Floki.find(~s(#event-select option[value="#{event.id}"])) |> Floki.text()
    end

    assert option.(full) == "02.05.2099 19:00 (Warteliste)"
    assert option.(queued) == "02.05.2099 19:00 (Warteliste)"
    assert option.(available) =~ "(2 Plätze verfügbar)"
    assert option.(inactive) =~ "(0 Plätze verfügbar)"
    assert option.(closed) =~ "(0 Plätze verfügbar)"
  end

  test "disabling signup keeps queue priority and staff booking", %{conn: conn} do
    datetime = ~N[2099-05-02 19:00:00]
    event = event_fixture(%{datetime: datetime, total_seats: 5})
    original = reservation_fixture(%{"event_id" => event.id, "seats" => "4"})
    attrs = %{event_id: event.id, name: "Guest", contact: "party@example.org", seats: 2, notice_minutes: 30}

    assert {:ok, entry} = Reservations.join_waitlist(attrs)
    assert_email_sent()
    assert {:ok, event} = SeatyReservation.Events.update_event(event, %{waitlist_enabled: false})
    assert {:ok, _} = Reservations.update_reservation(original, %{seats: 2})

    page = conn |> get(~p"/reservations/new") |> html_response(200) |> Floki.parse_document!()
    option = Floki.find(page, ~s(#event-select option[value="#{event.id}"]))
    assert Floki.text(option) == "02.05.2099 19:00 (0 Plätze verfügbar)"
    [data] = Floki.attribute(page, "#event-select", "data-availability")
    assert Jason.decode!(data)[to_string(event.id)] == %{
             "active" => true,
             "seats" => 0,
             "waitlist_enabled" => false
           }

    signup = post(conn, ~p"/reservations", intent: "waitlist", reservation: attrs)
    assert Phoenix.Flash.get(signup.assigns.flash, :error) =~ "keine Anmeldungen zur Warteliste"
    assert [%{id: id}] = Reservations.waiting_list(event.id)
    assert id == entry.id
    refute_email_sent()

    direct = post(conn, ~p"/reservations", reservation: %{attrs | seats: 1})
    assert Phoenix.Flash.get(direct.assigns.flash, :error) =~ "nicht genügend Plätze direkt buchbar"
    refute_email_sent()

    staff = editor_conn(conn)
    path = ~p"/events/#{event}/waiting-list/#{entry.id}/promote"
    assert redirected_to(post(staff, path)) == ~p"/events/#{event}"
    assert_email_sent()
    assert Reservations.waiting_list(event.id) == []

    direct = post(conn, ~p"/reservations", reservation: %{attrs | seats: 1})
    assert redirected_to(direct) =~ "?token="
    assert_email_sent()

    assert {:ok, _} = SeatyReservation.Events.update_event(event, %{waitlist_enabled: true})
    assert {:ok, _} = Reservations.join_waitlist(attrs)
    assert_email_sent()
  end

  test "the guest must explicitly select a waiting list deadline", %{conn: conn} do
    event = event_fixture(%{datetime: ~N[2099-05-02 19:00:00], total_seats: 5})
    reservation_fixture(%{"event_id" => event.id, "seats" => "5"})
    attrs = %{event_id: event.id, name: "Queue guest", seats: 3, contact: "party@example.org"}

    page = conn |> get(~p"/reservations/new") |> html_response(200) |> Floki.parse_document!()
    assert Floki.text(Floki.find(page, "label[for=waitlist-notice]")) =~
             "Wie spontan sind Sie, falls Karten frei werden?"

    assert [{"option", [{"value", ""}], _} | _] =
             Floki.find(page, "#waitlist-notice[required] option")

    assert Floki.find(page, "#waitlist-notice option[selected]") == []

    choices =
      for {"option", [{"value", value}], [label]} <- Floki.find(page, "#waitlist-notice option"),
          value != "" do
        {value, label}
      end

    assert choices == [
          {"30", "Sehr spontan (Reservierung am Tag der Aufführung noch machbar für mich)"},
          {"1440", "Spontan (Reservierung bis spätestens am Tag vor der Aufführung)"},
          {"2880", "Etwas spontan (Reservierung bis spätestens zwei Tage vor der Aufführung)"},
          {"4320", "Mit etwas Vorlauf (Reservierung bis spätestens drei Tage vor der Aufführung)"},
          {"10080", "Mit mehr Vorlauf (Reservierung bis spätestens eine Woche vor der Aufführung)"}
           ]

    assert Floki.find(page, "#waitlist-fields[disabled] #waitlist-balcony-ok[type=checkbox]") != []
    assert Floki.find(page, "#waitlist-balcony-ok[checked]") == []
    assert Floki.text(page) =~ "Ich bin auch mit Plätzen auf der Empore einverstanden."
    assert Floki.text(page) =~ "Wie sind die Plätze auf der Empore?"
    assert Floki.text(Floki.find(page, "section[aria-labelledby=faq-heading] details")) =~ "Auf der Empore stehen Tische etwas abseits des Hauptbereichs. Die Sicht auf die Bühne ist gut, ähnlich wie von den hinteren Plätzen im Saal."
    refute Floki.text(Floki.find(page, "form")) =~ "Auf der Empore stehen Tische"
    refute Floki.text(page) =~ "Wenn zu wenige Plätze frei sind"

    for request <- [attrs, Map.put(attrs, :notice_minutes, "")] do
      assert redirected_to(post(conn, ~p"/reservations", intent: "waitlist", reservation: request)) ==
               ~p"/reservations/new"
    end

    assert Reservations.waiting_list(event.id) == []
    refute_email_sent()
  end

  test "the event table links every party that fits and refreshes after booking", %{conn: conn} do
    event = event_fixture(%{datetime: ~N[2099-05-02 19:00:00], total_seats: 10})
    original = reservation_fixture(%{"event_id" => event.id, "seats" => "10"})
    attrs = %{event_id: event.id, name: "Queue guest", seats: 7, contact: "large@example.org", notice_minutes: 30}
    {:ok, large} = Reservations.join_waitlist(attrs)
    refute large.balcony_ok
    {:ok, medium} = Reservations.join_waitlist(%{attrs | seats: 3, contact: "medium@example.org"})
    {:ok, small} = Reservations.join_waitlist(%{attrs | seats: 2, contact: "small@example.org"})
    assert {:ok, _} = Reservations.update_reservation(original, %{seats: 7})

    event_path = ~p"/events/#{event}"
    large_path = ~p"/events/#{event}/waiting-list/#{large.id}/promote"
    medium_path = ~p"/events/#{event}/waiting-list/#{medium.id}/promote"
    small_path = ~p"/events/#{event}/waiting-list/#{small.id}/promote"
    staff = editor_conn(conn)
    page = html_response(get(staff, event_path), 200)

    assert page =~ ~s(id="waiting-list")
    assert page =~ "Waiting list"
    assert page =~ "Remaining capacity: 3"
    assert Reservations.public_availability(event) == 0
    assert page =~ "Create reservation"
    assert page =~ "large@example.org"
    refute page =~ large_path
    assert page =~ medium_path
    assert page =~ small_path
    reader_page = html_response(get(reader_conn(conn), event_path), 200)
    refute reader_page =~ medium_path
    refute reader_page =~ "Remove from waiting list"

    document = Floki.parse_document!(page)
    remove = "#waiting-entry-#{small.id}-actions button[role=menuitem][data-method=delete]"
    assert Floki.attribute(document, remove, "data-confirm") == ["Remove this waiting list entry?"]

    listing = staff |> get(~p"/events") |> html_response(200) |> Floki.parse_document!()
    assert [row] = Floki.find(listing, "#events tr:has(a[href='#{event_path}'])")
    refute Floki.text(row) =~ "Sold out"

    assert redirected_to(post(staff, medium_path)) == event_path
    refute html_response(get(staff, event_path), 200) =~ small_path
    assert {:error, :unavailable} = Reservations.promote_waitlist(event.id, small.id)
  end

  test "staff can remove a waiting party after an email request", %{conn: conn} do
    event = event_fixture(%{datetime: ~N[2099-05-02 19:00:00], total_seats: 5})
    other_event = event_fixture()
    booking = reservation_fixture(%{"event_id" => event.id, "seats" => "4"})
    attrs = %{event_id: event.id, name: "Queue guest", seats: 3, contact: "party@example.org", notice_minutes: 30}
    {:ok, entry} = Reservations.join_waitlist(attrs)
    assert {:ok, _} = Reservations.update_reservation(booking, %{seats: 3})

    event_path = ~p"/events/#{event}"
    remove_path = ~p"/events/#{event}/waiting-list/#{entry.id}"
    staff = editor_conn(conn)

    assert redirected_to(delete(reader_conn(conn), remove_path)) == ~p"/"
    assert {:error, :unavailable} = Reservations.remove_waitlist_entry(other_event.id, entry.id)
    assert Reservations.public_availability(event) == 0
    assert html_response(get(staff, event_path), 200) =~ remove_path
    assert redirected_to(delete(staff, remove_path)) == event_path
    assert Reservations.waiting_list(event.id) == []
    assert Reservations.public_availability(event) == 2
  end

  test "old guest withdrawal URLs have no routes" do
    for method <- ["GET", "DELETE"] do
      assert :error = Phoenix.Router.route_info(SeatyReservationWeb.Router, method, "/waiting-list/old-token", "localhost")
    end
  end
end
