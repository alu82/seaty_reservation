defmodule SeatyReservationWeb.ReservationFollowUpTest do
  use SeatyReservationWeb.ConnCase

  alias SeatyReservation.{Allocations, Repo, Reservations}

  import Ecto.Query
  import SeatyReservation.EventsFixtures
  import SeatyReservation.ReservationsFixtures

  test "queues new guest comments and ignores supplied status", %{conn: conn} do
    event = event_fixture()

    open =
      reservation_fixture(%{
        "event_id" => event.id,
        "comment" => "Near the Auer family",
        "follow_up_status" => "done"
      })

    plain = reservation_fixture(%{"event_id" => event.id, "comment" => "  ", "internal_comment" => "ok"})
    assert open.follow_up_status == :open
    assert plain.follow_up_status == :untracked
    assert plain.internal_comment == "ok"
    assert Reservations.count_open_follow_ups(event.id) == 1

    guest = get(conn, ~p"/reservations/#{open}?token=#{open.token}") |> html_response(200)
    refute guest =~ "To do"
    refute guest =~ "Mark done"
  end

  test "filters by event and to-do status and exposes accessible staff-only controls", %{conn: conn} do
    first_event = event_fixture()
    other_event = event_fixture()
    match = reservation_fixture(%{"event_id" => first_event.id, "name" => "Match", "comment" => "Near the stage"})
    reservation_fixture(%{"event_id" => first_event.id, "name" => "Other", "comment" => "Near the door"})
    reservation_fixture(%{"event_id" => other_event.id, "name" => "Match", "comment" => "Near the stage"})
    reservation_fixture(%{"event_id" => first_event.id, "name" => "Match", "comment" => ""})
    cancelled = reservation_fixture(%{"event_id" => first_event.id, "name" => "Cancelled guest", "comment" => "Near the stage"})
    assert {:ok, _} = Reservations.update_reservation(cancelled, %{seats: 0})

    params = %{event_id: first_event.id, q: "Match", todo: "1"}
    reader = reader_conn(conn)
    reader_doc = get(reader, ~p"/reservations?#{params}") |> html_response(200) |> Floki.parse_document!()
    assert length(Floki.find(reader_doc, "#reservations > tbody")) == 2
    assert [row] = Floki.find(reader_doc, "#reservation-#{match.id}-summary")
    assert Floki.find(row, "button[name=status], a[href*='/edit']") == []
    assert Floki.find(row, "[role=img][aria-label='To do'] .hero-flag-solid") != []
    assert [mobile_flags] = Floki.find(reader_doc, "#reservation-#{match.id}-details .reservation-detail-flags")
    assert [_] = Floki.find(mobile_flags, "[role=img][aria-label='To do'] .hero-flag-solid")
    assert Floki.find(mobile_flags, "button[name=status]") == []
    assert Floki.text(reader_doc) =~ "To do (2)"
    assert Floki.attribute(reader_doc, "button[name=todo]", "aria-pressed") == ["true"]

    controls =
      Floki.find(reader_doc, "main nav[aria-label], main form[aria-label]")
      |> Floki.attribute("aria-label")

    assert controls == ["Filter reservations by event", "Filter reservations by to-do status"]

    refute Floki.text(row) =~ "Mark done"
    assert redirected_to(patch(reader, ~p"/reservations/#{match}/follow_up", status: "done")) == "/"
    assert redirected_to(patch(conn, ~p"/reservations/#{match}/follow_up", status: "done")) == "/users/log_in"
    assert Reservations.get_reservation!(match.id).follow_up_status == :open

    editor = editor_conn(conn)
    list_params = Map.put(params, :from_list, "1")
    action = ~p"/reservations/#{match}/follow_up?#{list_params}"
    editor_filtered = get(editor, ~p"/reservations?#{params}") |> html_response(200) |> Floki.parse_document!()
    for selector <- ["td.reservation-flags", ".reservation-detail-flags"] do
      assert [flag_section] = Floki.find(editor_filtered, "#reservation-#{match.id} #{selector}")
      assert Floki.attribute(flag_section, "form", "action") == [action]
      assert [flag] = Floki.find(flag_section, "button[name=status][aria-label='To do']")
      assert Floki.attribute(flag, "aria-pressed") == ["true"]
      assert Floki.attribute(flag, "value") == ["done"]
      assert Floki.attribute(flag, "title") == ["Mark done"]
      assert Floki.find(flag, ".hero-flag-solid.h-5.w-5.text-warning") != []
      assert Floki.find(flag, "*.bg-warning-surface") == []
    end

    assert_overview_redirect(patch(editor, action, status: "done"), params)
    assert Reservations.get_reservation!(match.id).follow_up_status == :done

    editor_doc = get(editor, ~p"/reservations") |> html_response(200) |> Floki.parse_document!()
    for label <- ["Flag", "Reopen"] do
      flags = Floki.find(editor_doc, "#reservations button[title='#{label}'][value=open][aria-pressed=false]")
      assert [_, _] = flags
      assert [_, _] = Floki.find(flags, ".hero-flag.h-5.w-5.text-text-secondary")
      assert Floki.find(flags, "*.bg-warning-surface") == []
    end

    assert_overview_redirect(patch(editor, action, status: "open"), params)
    assert Reservations.get_reservation!(match.id).follow_up_status == :open

    cancelled_doc =
      get(editor, ~p"/reservations?#{%{q: cancelled.code}}")
      |> html_response(200)
      |> Floki.parse_document!()

    for selector <- ["td.reservation-flags", ".reservation-detail-flags"] do
      assert [flags] = Floki.find(cancelled_doc, "#reservation-#{cancelled.id} #{selector}")
      assert Floki.text(flags) =~ "Cancelled"
      assert Floki.find(flags, "button[name=status]") == []
    end
  end

  test "regular edits stay open and saving with completion is atomic", %{conn: conn} do
    event = event_fixture(%{datetime: NaiveDateTime.add(NaiveDateTime.utc_now(), 86_400, :second)})
    booking = reservation_fixture(%{"event_id" => event.id, "comment" => "Please use row 2"})
    editor = editor_conn(conn)
    filters = %{event_id: event.id, q: "row", todo: "1"}
    return_params = Map.put(filters, :from_list, "1")

    edit_path = ~p"/reservations/#{booking}/edit?#{return_params}"
    edit_doc = get(editor, edit_path) |> html_response(200) |> Floki.parse_document!()
    assert edit_doc |> Floki.find("button[name=complete_follow_up]") |> Floki.text() |> String.trim() == "Save and mark done"

    path = ~p"/reservations/#{booking}?#{return_params}"
    attrs = %{"event_id" => to_string(event.id), "name" => booking.name, "seats" => "2", "preferred_row" => "2"}
    assert_overview_redirect(patch(editor, path, reservation: attrs), filters)
    assert %{preferred_row: "2", follow_up_status: :open} = Reservations.get_reservation!(booking.id)

    invalid = Map.merge(attrs, %{"name" => "", "preferred_row" => "3"})
    response = patch(editor, path, reservation: invalid, complete_follow_up: "1")
    assert html_response(response, 200) =~ "Save and mark done"
    assert %{preferred_row: "2", follow_up_status: :open} = Reservations.get_reservation!(booking.id)

    completed = patch(editor, path, reservation: Map.put(attrs, "preferred_row", "3"), complete_follow_up: "1")
    assert_overview_redirect(completed, filters)

    assert %{preferred_row: "3", follow_up_status: :done} = Reservations.get_reservation!(booking.id)
  end

  test "flagging, completing, and reopening preserve allocation freshness; cancelled bookings leave the queue" do
    event = event_fixture()
    booking = reservation_fixture(%{"event_id" => event.id, "comment" => ""})
    timestamp = NaiveDateTime.utc_now() |> NaiveDateTime.add(-60, :second) |> NaiveDateTime.truncate(:second)
    Repo.update_all(from(r in Reservations.Reservation, where: r.id == ^booking.id), set: [updated_at: timestamp])
    {:ok, allocation} = Allocations.persist_allocation(event.id)

    assert :ok = Reservations.set_follow_up_status(booking, :open)
    assert :ok = Reservations.set_follow_up_status(booking, :done)
    assert :ok = Reservations.set_follow_up_status(booking, :open)
    assert {:ok, _} = Reservations.update_reservation(booking, %{}, complete_follow_up: true)
    assert Reservations.get_reservation!(booking.id).updated_at == timestamp
    assert Allocations.is_up_to_date(allocation)

    assert :ok = Reservations.set_follow_up_status(booking, :open)
    assert {:ok, _} = Reservations.update_reservation(booking, %{seats: 0, internal_comment: "storniert"})
    assert Reservations.count_open_follow_ups(event.id) == 0
    assert {:error, :unavailable} = Reservations.set_follow_up_status(booking, :open)
  end
  defp assert_overview_redirect(conn, params) do
    uri = redirected_to(conn) |> URI.parse()
    assert uri.path == "/reservations"
    assert URI.decode_query(uri.query) == Map.new(params, fn {key, value} -> {to_string(key), to_string(value)} end)
  end
end
