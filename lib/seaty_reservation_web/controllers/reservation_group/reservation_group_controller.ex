defmodule SeatyReservationWeb.ReservationGroupController do
  use SeatyReservationWeb, :controller

  alias SeatyReservation.{Authorization, Events, Reservations}
  alias SeatyReservation.Reservations.ReservationGroup

  @review_salt "seating group review"

  plug :load_event
  plug :load_group when action in [:show, :review_edit, :update, :priority, :delete]

  def new(conn, _params), do: render_form(conn, nil)
  def show(conn, _params), do: render_form(conn, nil)

  def review_new(conn, params), do: review(conn, params)
  def review_edit(conn, params), do: review(conn, params)

  def create(conn, params), do: save(conn, params)
  def update(conn, params), do: save(conn, params)

  def priority(conn, params) do
    %{event: event, group: group} = conn.assigns

    case Reservations.set_group_priority(event, group, params["priority"]) do
      {:ok, _group} ->
        conn
        |> put_flash(:info, "Group priority updated.")
        |> redirect(to: ~p"/events/#{event}/reservation_groups/#{group}")

      {:error, reason} ->
        handle_error(conn, reason)
    end
  end

  def delete(conn, _params) do
    %{event: event, group: group} = conn.assigns

    case Reservations.delete_group(event, group) do
      {:ok, _group} ->
        conn
        |> put_flash(:info, "Group removed. All reservations were kept.")
        |> redirect(to: ~p"/reservations?event_id=#{event.id}")

      {:error, reason} ->
        handle_error(conn, reason)
    end
  end

  defp review(conn, params) do
    %{event: event, group: group, current_user: user} = conn.assigns

    case Reservations.review_group(event, group, Map.get(params, "members", [])) do
      {:ok, review} ->
        ids = Enum.map(review.selected, &Integer.to_string(&1.id))
        token = Phoenix.Token.sign(conn, @review_salt,
          {user.id, event.id, group && group.id, ids, review.snapshot}
        )

        render(conn, :review, review: review, review_token: token)

      {:error, reason} ->
        render_form(put_flash(conn, :error, error_message(reason)), params["members"] || [])
    end
  end

  defp save(conn, params) do
    %{event: event, group: group, current_user: user} = conn.assigns
    key = {user.id, event.id, group && group.id}

    with token when is_binary(token) <- params["review_token"],
         {:ok, {user_id, event_id, group_id, ids, snapshot}} <-
           Phoenix.Token.verify(conn, @review_salt, token, max_age: 900),
         ^key <- {user_id, event_id, group_id},
         {:ok, result} <- Reservations.save_group(event, group, ids, snapshot) do
      case result do
        :dissolved ->
          conn
          |> put_flash(:info, "Group removed. All reservations were kept.")
          |> redirect(to: ~p"/reservations?event_id=#{event.id}")

        group ->
          conn
          |> put_flash(:info, "Seating group saved.")
          |> redirect(to: ~p"/events/#{event}/reservation_groups/#{group}")
      end
    else
      _ -> handle_error(conn, :stale)
    end
  end

  defp render_form(conn, selected) do
    %{event: event, group: group, current_user: user} = conn.assigns
    group_id = group && group.id
    reservations = Reservations.get_reservations_by_event(event.id)
    members = Enum.filter(reservations, &(group_id && &1.reservation_group_id == group_id))
    available = Enum.filter(reservations, &(&1.seats > 0 && is_nil(&1.reservation_group_id)))
    permissions = Authorization.can(user.role)

    render(conn, :show,
      members: members,
      available: available,
      selected: if(is_list(selected), do: selected, else: Enum.map(members, &to_string(&1.id))),
      editable: is_nil(group) || Authorization.update?(permissions, ReservationGroup)
    )
  end

  defp handle_error(conn, :stale) do
    conn
    |> put_flash(:error, error_message(:stale))
    |> redirect(to: ~p"/reservations?event_id=#{conn.assigns.event.id}")
  end

  defp handle_error(conn, reason) do
    render_form(put_flash(conn, :error, error_message(reason)), nil)
  end

  defp error_message(:too_few), do: "Select at least two reservations."
  defp error_message(:invalid_selection), do: "Select active reservations from this performance that are available for this group."
  defp error_message(:invalid_priority), do: "Enter a valid whole number for the priority."
  defp error_message(:stale), do: "The reservations or group changed. Review the selection again."

  defp load_event(conn, _opts) do
    conn
    |> assign(:event, Events.get_event!(conn.path_params["event_id"]))
    |> assign(:group, nil)
  end

  defp load_group(conn, _opts) do
    case Reservations.get_reservation_group(conn.assigns.event.id, conn.path_params["id"]) do
      nil ->
        conn |> handle_error(:stale) |> halt()

      group ->
        assign(conn, :group, group)
    end
  end
end
