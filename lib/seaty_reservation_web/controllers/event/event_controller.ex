defmodule SeatyReservationWeb.EventController do
  use SeatyReservationWeb, :controller

  alias SeatyReservation.Events
  alias SeatyReservation.Events.Event
  alias SeatyReservation.Reservations
  alias SeatyReservation.Productions

  def index(conn, params) do
    productions = Productions.list_productions()
    production = Enum.find(productions, &(to_string(&1.id) == params["production_id"]))
    events = Events.list_events(production)
    reserved_seats = Reservations.get_reservation_count() |> Map.new()

    render(conn, :index,
      events: events,
      reserved_seats: reserved_seats,
      productions: productions,
      production: production
    )
  end

  def new(conn, _params) do
    changeset = Events.change_event(%Event{})
    productions = Productions.list_productions() |> Enum.map(&{&1.name, &1.id})
    render(conn, :new, changeset: changeset, productions: productions)
  end

  def create(conn, %{"event" => event_params}) do
    case Events.create_event(event_params) do
      {:ok, event} ->
        conn
        |> put_flash(:info, "Event created successfully.")
        |> redirect(to: ~p"/events/#{event}")

      {:error, %Ecto.Changeset{} = changeset} ->
        productions = Productions.list_productions() |> Enum.map(&{&1.name, &1.id})
        render(conn, :new, changeset: changeset, productions: productions)
    end
  end

  def show(conn, %{"id" => id}) do
    event = Events.get_event!(id, preload: [:production])
    allocations = SeatyReservation.Allocations.list_allocations_by_event(id)
    render(conn, :show, event: event, allocations: allocations, waiting: Reservations.waiting_list(id), available: event.total_seats - Reservations.get_reservation_count(id))
  end

  def promote(conn, %{"id" => id, "entry_id" => entry_id}) do
    {kind, message} = case Reservations.promote_waitlist(id, entry_id) do
      {:ok, _} -> {:info, "Reservation created and confirmation sent."}
      {:mail_failed, _} -> {:error, "Reservation created. Use the reservation page to resend the email."}
      _ -> {:error, "This entry cannot be booked. Check its deadline and the available seats."}
    end
    conn |> put_flash(kind, message) |> redirect(to: ~p"/events/#{id}")
  end

  def remove_waitlist_entry(conn, %{"id" => event_id, "entry_id" => entry_id}) do
    {kind, message} =
      case Reservations.remove_waitlist_entry(event_id, entry_id) do
        :ok -> {:info, "Waiting list entry removed."}
        {:error, :unavailable} -> {:error, "Waiting list entry is no longer available."}
      end

    conn
    |> put_flash(kind, message)
    |> redirect(to: ~p"/events/#{event_id}")
  end

  def edit(conn, %{"id" => id}) do
    event = Events.get_event!(id)
    changeset = Events.change_event(event)
    productions = Productions.list_productions() |> Enum.map(&{&1.name, &1.id})
    render(conn, :edit, event: event, changeset: changeset, productions: productions)
  end

  def update(conn, %{"id" => id, "event" => event_params}) do
    event = Events.get_event!(id)

    case Events.update_event(event, event_params) do
      {:ok, event} ->
        conn
        |> put_flash(:info, "Event updated successfully.")
        |> redirect(to: ~p"/events/#{event}")

      {:error, %Ecto.Changeset{} = changeset} ->
        productions = Productions.list_productions() |> Enum.map(&{&1.name, &1.id})
        render(conn, :edit, event: event, changeset: changeset, productions: productions)
    end
  end

  def delete(conn, %{"id" => id}) do
    event = Events.get_event!(id)
    {:ok, _event} = Events.delete_event(event)

    conn
    |> put_flash(:info, "Event deleted successfully.")
    |> redirect(to: ~p"/events")
  end
end
