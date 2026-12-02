defmodule SeatyReservationWeb.ReservationController do
  use SeatyReservationWeb, :controller

  require Logger

  alias SeatyReservation.Reservations
  alias SeatyReservation.Reservations.Reservation
  alias SeatyReservation.Events
  alias SeatyReservation.Productions
  alias SeatyReservation.ReservationEmail
  alias SeatyReservation.Mailer

  def index(conn, params) do
    event = if event_id = params["event_id"], do: Events.get_event!(event_id, preload: [:production])
    event_id = event && event.id
    search = if is_binary(params["q"]), do: String.trim(params["q"]), else: ""
    todo_only = params["todo"] == "1"

    events =
      [event | Events.get_all_future(preload: [:production])]
      |> Enum.reject(&is_nil/1)
      |> Enum.uniq_by(& &1.id)
      |> Enum.sort_by(& &1.datetime, NaiveDateTime)

    render(conn, :index,
      reservations: Reservations.list_reservations_for_overview(event_id, todo_only),
      todo_only: todo_only,
      todo_count: Reservations.count_open_follow_ups(event_id),
      events: events,
      event: event,
      search: search,
      groups: Reservations.list_group_summaries(event_id)
    )
  end

  def index_csv(conn, params) do
    reservations =
      case Map.fetch(params, "production_id") do
        {:ok, id} ->
          production = Productions.get_production!(id)
          Reservations.list_reservations_for_production(production.id)

        :error ->
          Reservations.list_reservations()
      end

    csv_data = convert_to_csv(reservations)

    conn
    |> put_resp_content_type("text/csv")
    |> put_resp_header("content-disposition", "attachment; filename=\"reservations.csv\"")
    |> send_resp(200, csv_data)
  end

  def new(conn, _params) do
    changeset = Reservations.change_reservation(%Reservation{})
    render(conn, :new, changeset: changeset, events: get_public_events_for_dropdown())
  end

  def create(conn, %{"intent" => "waitlist", "reservation" => attrs}) do
    message = case Reservations.join_waitlist(attrs) do
      {:ok, _} -> {:info, gettext("You are on the waiting list. Check your email for details.")}
      {:mail_failed, _} -> {:error, gettext("Your entry was saved, but email delivery failed. Please contact the box office.")}
      {:error, :waitlist_disabled} -> {:error, gettext("Waiting list signup is closed for this performance.")}
      {:error, :available} -> {:info, gettext("Seats are available. Please reserve directly.")}
      {:error, :closed} -> {:error, gettext("The performance or your chosen waiting period has closed.")}
      _ -> {:error, gettext("Check your email and party size. Your party must fit within the performance capacity.")}
    end
    {kind, text} = message
    conn |> put_flash(kind, text) |> redirect(to: ~p"/reservations/new")
  end

  def create(conn, %{"reservation" => attrs}) do
    case Reservations.book_public(attrs) do
      {:ok, {reservation, event}} ->
        deliver(ReservationEmail.confirmation(reservation, event))
        conn |> put_flash(:info, gettext("Reservierung erfolgreich angelegt."))
        |> redirect(to: ~p"/reservations/#{reservation}?token=#{reservation.token}")
      {:error, :closed} ->
        conn |> put_flash(:error, gettext("The performance or your chosen waiting period has closed."))
        |> redirect(to: ~p"/reservations/new")
      {:error, :capacity_waitlist_disabled} ->
        conn
        |> put_flash(:error, gettext("There are not enough seats available to book for your party."))
        |> redirect(to: ~p"/reservations/new")
      {:error, :capacity} ->
        conn |> put_flash(:error, gettext("Too few seats. You can join the waiting list for your whole party."))
        |> redirect(to: ~p"/reservations/new")
      {:error, changeset} -> render_invalid_reservation(conn, changeset)
    end
  end

  defp render_invalid_reservation(conn, changeset) do
    render(conn, :new,
      changeset: %{changeset | action: :insert},
      events: get_public_events_for_dropdown()
    )
  end

  def show(conn, %{"id" => id, "token" => token}) do
    reservation = Reservations.get_reservation!(id)

    if reservation.token == token do
      event = Events.get_event!(reservation.event_id)
      render(conn, :show, reservation: reservation, event: event)
    else
      conn
      |> put_flash(:error, gettext("Reservierung nicht vorhanden oder kein Zugriff."))
      |> redirect(to: ~p"/reservations/new")
    end
  end

  def edit(conn, %{"id" => id} = params) do
    reservation = Reservations.get_reservation!(id)
    render_edit(conn, reservation, Reservations.change_reservation(reservation), list_params(params))
  end

  def update(conn, %{"id" => id, "reservation" => reservation_params} = params) do
    return_params = list_params(params)
    complete_follow_up = params["complete_follow_up"] == "1"
    reservation = Reservations.get_reservation!(id)

    case Reservations.update_reservation(reservation, reservation_params, complete_follow_up: complete_follow_up) do
      {:ok, reservation} ->
        if reservation_params["resend_mail"] == "true" do
          event = Events.get_event!(reservation_params["event_id"])
          deliver(ReservationEmail.confirmation(reservation, event))
        end

        conn
        |> put_flash(:info, "Reservation #{reservation.code} updated successfully.")
        |> redirect(to: list_path(return_params, reservation.event_id))

      {:error, %Ecto.Changeset{} = changeset} ->
        if match?({_, [validation: :capacity]}, changeset.errors[:seats]) do
          conn |> put_flash(:error, "There are not enough seats available. Please choose another performance.")
          |> redirect(to: ~p"/reservations/#{id}/edit?#{return_params}")
        else
          render_edit(conn, reservation, changeset, return_params)
        end
    end
  end

  def follow_up(conn, %{"id" => id} = params) do
    reservation = Reservations.get_reservation!(id)

    conn =
      case params["status"] do
        "open" -> follow_up_flash(conn, Reservations.set_follow_up_status(reservation, :open))
        "done" -> follow_up_flash(conn, Reservations.set_follow_up_status(reservation, :done))
        _ -> follow_up_flash(conn, {:error, :unavailable})
      end

    redirect(conn, to: list_path(list_params(params), reservation.event_id))
  end

  def cancel(conn, %{"id" => id} = params) do
    return_params = list_params(params)
    reservation = Reservations.get_reservation!(id)

    case Reservations.update_reservation(reservation, %{
           "seats" => 0,
           "internal_comment" => "storniert",
           "prio" => 0
         }) do
      {:ok, reservation} ->
        # Send cancellation email
        event = Events.get_event!(reservation.event_id)
        deliver(ReservationEmail.cancellation(reservation, event))

        conn
        |> put_flash(
          :info,
          "Reservation #{reservation.code} cancelled successfully and cancellation email sent."
        )
        |> redirect(to: ~p"/reservations/#{id}/edit?#{return_params}")

      {:error, %Ecto.Changeset{} = changeset} ->
        render_edit(conn, reservation, changeset, return_params)
    end
  end

  def delete(conn, %{"id" => id}) do
    reservation = Reservations.get_reservation!(id)
    {:ok, reservation} = Reservations.delete_reservation(reservation)

    conn
    |> put_flash(:info, "Reservation #{reservation.code} deleted successfully.")
    |> redirect(to: ~p"/reservations")
  end

  defp follow_up_flash(conn, :ok), do: conn

  defp follow_up_flash(conn, {:error, :unavailable}) do
    put_flash(conn, :error, "This reservation’s to-do status could not be changed.")
  end

  defp list_params(%{"from_list" => "1"} = params) do
    params
    |> Map.take(["event_id", "q", "todo", "from_list"])
    |> Map.filter(fn {_key, value} -> is_binary(value) end)
  end

  defp list_params(_params), do: %{}

  defp list_path(%{"from_list" => "1"} = params, _event_id) do
    ~p"/reservations?#{Map.delete(params, "from_list")}"
  end

  defp list_path(_params, event_id), do: ~p"/reservations/?event_id=#{event_id}"

  defp render_edit(conn, reservation, changeset, params) do
    render(conn, :edit,
      reservation: reservation,
      changeset: changeset,
      events: get_events_for_dropdown(),
      list_params: params,
      return_path: if(params == %{}, do: ~p"/reservations", else: list_path(params, reservation.event_id))
    )
  end

  defp deliver(email) do
    case Mailer.deliver(email) do
      {:ok, _} -> :ok
      {:error, reason} -> Logger.error("Failed to deliver email: #{inspect(reason)}")
    end
  end

  defp get_public_events_for_dropdown do
    Enum.map(Events.get_all_future(), fn event ->
      %{
        id: event.id,
        datetime: event.datetime,
        seats: Reservations.public_availability(event),
        active: event.active,
        waitlist_enabled: event.waitlist_enabled
      }
    end)
  end

  defp get_events_for_dropdown() do
    Enum.map(
      Events.get_all_future(),
      fn ev ->
        {ev.datetime, Reservations.public_availability(ev), ev.active, ev.id}
      end
    )
  end

  defp convert_to_csv(reservations) do
    # Define the headers for the CSV file
    headers = [
      "id",
      "event_id",
      "code",
      "prio",
      "seats",
      "name",
      "contact",
      "group",
      "preferred_row",
      "comment",
      "internal_comment",
      "inserted_at"
    ]

    # Prepare the rows of data (mapping each reservation to a list of values)
    rows =
      Enum.map(reservations, fn reservation ->
        %{
          "id" => reservation.id,
          "event_id" => reservation.event_id,
          "code" => reservation.code,
          "prio" => reservation.prio,
          "seats" => reservation.seats,
          "name" => reservation.name,
          "contact" => reservation.contact,
          "group" => reservation.group,
          "preferred_row" => reservation.preferred_row,
          "comment" => reservation.comment,
          "internal_comment" => reservation.internal_comment,
          "inserted_at" => reservation.inserted_at
        }
      end)

    # Use the CSV library to generate the CSV data with proper handling of special characters
    # CSV.encode/1 returns an enumerable that you can convert to a string
    rows
    |> CSV.encode(headers: headers, separator: ?;, escape_formulas: true)
    # Join the CSV rows with newlines
    |> Enum.join()
  end
end
