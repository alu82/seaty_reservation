defmodule SeatyReservationWeb.ReservationGroupControllerTest do
  use SeatyReservationWeb.ConnCase

  alias SeatyReservation.Reservations
  import SeatyReservation.EventsFixtures
  import SeatyReservation.ReservationsFixtures
  import Swoosh.TestAssertions

  test "overview lists groups across events and filters to the selected event", %{conn: conn} do
    first = event_fixture(%{code: "MAT", datetime: ~N[2025-10-11 15:00:00]})
    second = event_fixture(%{code: "EVE", datetime: ~N[2025-10-11 19:00:00]})
    empty = event_fixture(%{code: "NXT"})

    groups =
      for event <- [first, second] do
        bookings =
          for seats <- [2, 3] do
            preferred_row = if seats == 2, do: "2, 5, 10, 13", else: "11, 12"
            reservation_fixture(%{"event_id" => event.id, "seats" => seats, "preferred_row" => preferred_row})
          end

        ids = Enum.map(bookings, &to_string(&1.id))
        {:ok, review} = Reservations.review_group(event, nil, ids)
        {:ok, group} = Reservations.save_group(event, nil, ids, review.snapshot)
        group
      end

    [first_group, second_group] = groups
    first_path = ~p"/events/#{first}/reservation_groups/#{first_group}"
    second_path = ~p"/events/#{second}/reservation_groups/#{second_group}"
    editor = editor_conn(conn)

    all = get(editor, ~p"/reservations") |> html_response(200)
    {reservations_at, _} = :binary.match(all, ~s(id="reservations"))
    {groups_at, _} = :binary.match(all, ~s(id="groups"))
    assert reservations_at < groups_at

    all_doc = Floki.parse_document!(all)
    for selector <- ["td.reservation-flags", ".reservation-detail-flags"] do
      badges = Floki.find(all_doc, "#reservations #{selector} a")
      assert Enum.map(badges, &(Floki.text(&1) |> String.trim())) == List.duplicate("Group 1", 4)
      assert Floki.attribute(badges, "href") == [first_path, first_path, second_path, second_path]
      assert length(Floki.find(badges, "a.text-compact.text-interactive.border.bg-transparent.no-underline[href]:not([role])")) == 4
      assert Floki.find(badges, "a > *") == []
    end

    assert Floki.find(all_doc, "#reservations td[colspan] dl a[href*='/reservation_groups/']") == []
    assert Floki.attribute(all_doc, "#reservations [role=menu] a:has(.hero-user-group)", "href") ==
             [first_path, first_path, second_path, second_path]

    expected_rows = [["2", "5", "10", "13"], ["11", "12"], ["2", "5", "10", "13"], ["11", "12"]]

    for selector <- ["td.reservation-flags", ".reservation-detail-flags"] do
      for {flags, rows} <- Enum.zip(Floki.find(all_doc, "#reservations #{selector}"), expected_rows) do
        assert Floki.attribute(flags, "rect.fill-interactive", "data-row") == rows
        preferred = "Preferred row: #{Enum.join(rows, ", ")}"
        balcony = rows |> Enum.take(-2) |> Enum.join(", ")
        assert Floki.attribute(flags, "span[role=img]", "aria-label") == ["#{preferred}. Balcony rows: #{balcony}"]
        assert Floki.attribute(flags, "span[role=img]", "title") == [preferred]
        assert [_] = Floki.find(flags, "form:has(button[aria-pressed=true]) + a[href] + [role=img]")
      end
    end

    assert Floki.text(Floki.find(all_doc, "nav a[aria-current=page]")) =~ "All events"
    assert Floki.text(Floki.find(all_doc, "#groups")) =~ "MAT · 11.10.2025 15:00"
    assert Floki.text(Floki.find(all_doc, "#groups")) =~ "EVE · 11.10.2025 19:00"
    assert Floki.attribute(all_doc, "#groups tbody a:not([role=menuitem])", "href") |> Enum.member?(second_path)
    refute Floki.text(Floki.find(all_doc, "#groups")) =~ "Create seating group"

    filtered =
      get(editor, ~p"/reservations?event_id=#{first.id}")
      |> html_response(200)
      |> Floki.parse_document!()

    refute Floki.text(Floki.find(filtered, "header")) =~ "MAT · 11.10.2025 15:00"
    assert Floki.text(Floki.find(filtered, "nav a[aria-current=page]")) =~ "MAT · 11.10.2025 15:00"
    assert Floki.attribute(filtered, "#groups tbody a:not([role=menuitem])", "href") == [first_path]
    assert [_] = Floki.find(filtered, "#groups tbody a.text-interactive.underline")
    assert Enum.map(Floki.find(filtered, "#groups tbody td:not(:last-child)"), &(Floki.text(&1) |> String.trim())) ==
             ["Group 1", "2", "5", "992"]

    assert Floki.find(filtered, "#groups > header h2#groups-heading") |> Floki.text() |> String.trim() ==
             "Seating groups"
    assert Floki.find(filtered, "#groups > header a") |> Floki.text() |> String.trim() ==
             "Create seating group"

    reader = reader_conn(conn)
    html = get(reader, ~p"/reservations?event_id=#{empty.id}") |> html_response(200)
    assert html =~ "No seating groups yet for this event."
    refute html =~ "Create seating group"
  end

  test "editor creates a group, reader can view it, and deletion keeps the guest link", %{conn: conn} do
    event = event_fixture()
    first = reservation_fixture(%{"event_id" => event.id, "name" => "First booking"})
    second = reservation_fixture(%{"event_id" => event.id})
    editor = editor_conn(conn)
    reader = reader_conn(conn)

    assert get(editor, ~p"/reservations?event_id=#{event.id}") |> html_response(200) =~ "Seating groups"
    assert get(editor, ~p"/events/#{event}/reservation_groups/new") |> html_response(200) =~ "First booking"
    assert redirected_to(get(conn, ~p"/events/#{event}/reservation_groups/new")) == "/users/log_in"

    denied = post(reader, ~p"/events/#{event}/reservation_groups/review", %{"members" => []})
    assert redirected_to(denied) == "/"

    preview = preview(editor, event, [first, second])
    assert preview =~ "Review group"
    assert Reservations.list_reservation_groups(event.id) == []

    saved =
      post(editor, ~p"/events/#{event}/reservation_groups", %{"review_token" => review_token(preview)})

    [group] = Reservations.list_reservation_groups(event.id)
    path = ~p"/events/#{event}/reservation_groups/#{group}"
    assert redirected_to(saved) == path
    overview = get(editor, ~p"/reservations?event_id=#{event.id}") |> html_response(200) |> Floki.parse_document!()
    assert Floki.attribute(overview, "#groups [role=menu] a", "href") == [path]
    assert Floki.find(overview, "#groups button[data-method=delete]") == []
    group_page = get(editor, path) |> html_response(200) |> Floki.parse_document!()
    assert [delete_action] = Floki.find(group_page, "details button[data-method=delete]")
    assert Floki.attribute(delete_action, "data-to") == [path]
    assert Floki.attribute(delete_action, "data-confirm") == ["Delete this group and keep its reservations?"]

    reader_overview = get(reader, ~p"/reservations?event_id=#{event.id}") |> html_response(200) |> Floki.parse_document!()
    assert Floki.find(reader_overview, "#groups [popovertarget]") == []
    assert Floki.attribute(reader_overview, "#groups tbody a", "href") == [path]

    reader_html = get(reader, path) |> html_response(200)
    assert reader_html =~ "First booking"
    assert reader_html =~ ~s(id="group-members")
    refute reader_html =~ ~s(name="members[]")
    refute reader_html =~ "Group settings"
    refute reader_html =~ "Delete this group"
    assert redirected_to(delete(reader, path)) == "/"

    assert redirected_to(delete(editor, path)) == ~p"/reservations?event_id=#{event.id}"
    assert get(conn, ~p"/reservations/#{first}?token=#{first.token}") |> html_response(200) =~ "First booking"
  end

  test "editor adds a booking and sets priority from the group page", %{conn: conn} do
    event = event_fixture()
    first = reservation_fixture(%{"event_id" => event.id, "comment" => "Please seat us near Ada."})
    second = reservation_fixture(%{"event_id" => event.id})
    third = reservation_fixture(%{"event_id" => event.id, "comment" => "Sitting with the Miller booking."})

    editor = editor_conn(conn)
    preview = preview(editor, event, [first, second])
    post(editor, ~p"/events/#{event}/reservation_groups", %{"review_token" => review_token(preview)})
    [group] = Reservations.list_reservation_groups(event.id)
    path = ~p"/events/#{event}/reservation_groups/#{group}"
    form = get(editor, path) |> html_response(200) |> Floki.parse_document!()
    assert length(Floki.find(form, ~s(input[name="members[]"][checked]))) == 2
    searchable_text = form |> Floki.find("[data-reservation-search-field]") |> Floki.text()
    assert searchable_text =~ first.comment
    assert searchable_text =~ third.comment
    refute Floki.raw_html(form) =~ first.contact
    assert [_] = Floki.find(form, "input#group-search[type=search][placeholder='Find by name, code, or comment']")
    assert [_] = Floki.find(form, "label[for=group-search].sr-only")
    assert [_] = Floki.find(form, "[data-group-search] button[type=button][aria-label='Clear search']")
    assert [_] = Floki.find(form, "[data-group-available] #group-search")
    assert [_] = Floki.find(form, "[data-group-available] [data-group-search-empty][hidden]")
    assert [] = Floki.find(form, "section[aria-labelledby=current-members-heading] #group-search, section[aria-labelledby=current-members-heading] [data-group-search-empty]")

    preview =
      post(editor, ~p"/events/#{event}/reservation_groups/#{group}/review", %{
        "members" => Enum.map([first, second, third], &to_string(&1.id))
      })
      |> html_response(200)

    assert redirected_to(patch(editor, path, %{"review_token" => review_token(preview)})) == path
    assert Reservations.get_reservation!(third.id).reservation_group_id == group.id

    priority_path = ~p"/events/#{event}/reservation_groups/#{group}/priority"
    assert redirected_to(patch(editor, priority_path, %{"priority" => "999"})) == path
    assert Enum.all?(Reservations.get_reservations_by_event(event.id), &(&1.prio == 999))
  end

  test "a stale review cannot group the bookings and cancellation keeps its email", %{conn: conn} do
    event = event_fixture()
    first = reservation_fixture(%{"event_id" => event.id})
    second = reservation_fixture(%{"event_id" => event.id})
    editor = editor_conn(conn)
    preview = preview(editor, event, [first, second])

    assert {:ok, _} = Reservations.update_reservation(first, %{seats: 3})
    rejected =
      post(editor, ~p"/events/#{event}/reservation_groups", %{"review_token" => review_token(preview)})

    assert redirected_to(rejected) == ~p"/reservations?event_id=#{event.id}"
    assert Reservations.list_reservation_groups(event.id) == []

    preview = preview(editor, event, [first, second])
    post(editor, ~p"/events/#{event}/reservation_groups", %{"review_token" => review_token(preview)})
    assert [_group] = Reservations.list_reservation_groups(event.id)

    patch(editor, ~p"/reservations/#{first}/cancel")
    assert_email_sent()
    assert Reservations.list_reservation_groups(event.id) == []
    assert %{seats: 0, prio: 0, internal_comment: "storniert"} = Reservations.get_reservation!(first.id)
  end

  defp preview(conn, event, reservations) do
    conn
    |> post(~p"/events/#{event}/reservation_groups/review", %{
      "members" => Enum.map(reservations, &to_string(&1.id))
    })
    |> html_response(200)
  end

  defp review_token(html) do
    html
    |> Floki.parse_document!()
    |> Floki.attribute("input[name=review_token]", "value")
    |> List.first()
  end
end
