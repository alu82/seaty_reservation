defmodule SeatyReservation.Reservations do
  @moduledoc """
  The Reservations context.
  """

  import Ecto.Query, warn: false
  alias SeatyReservation.Repo

  alias SeatyReservation.Reservations.{Reservation, ReservationGroup}
  alias SeatyReservation.Events.Event
  alias SeatyReservation.Events

  alias SeatyReservation.Reservations.WaitlistEntry
  alias SeatyReservation.{Mailer, ReservationEmail}

  def waiting_list(event_id), do: Repo.all(active_waitlist(event_id))

  defp active_waitlist(event_id) do
    now = waitlist_now()

    from entry in WaitlistEntry,
      where: entry.event_id == ^event_id and entry.expires_at > ^now,
      order_by: entry.id
  end

  # Performances are entered and displayed as venue-local wall times.
  defp waitlist_now, do: NaiveDateTime.from_erl!(:calendar.local_time())

  def waitlist_signup_open?(datetime) do
    datetime
    |> waitlist_deadline(30)
    |> NaiveDateTime.after?(waitlist_now())
  end

  defp waitlist_deadline(datetime, notice_minutes) do
    NaiveDateTime.add(datetime, -notice_minutes, :minute)
  end

  def public_availability(event) do
    if Repo.exists?(active_waitlist(event.id)) do
      0
    else
      event.total_seats - get_reservation_count(event.id)
    end
  end

  def book_public(attrs) do
    transaction(fn ->
      cs = validate_reservation_input(attrs) |> Ecto.Changeset.validate_number(:seats, greater_than: 0)
      unless cs.valid?, do: Repo.rollback(cs)
      event = Repo.get(Event, cs.changes.event_id)
      unless event && event.active, do: Repo.rollback(:closed)
      if cs.changes.seats > public_availability(event) do
        reason = if event.waitlist_enabled, do: :capacity, else: :capacity_waitlist_disabled
        Repo.rollback(reason)
      end

      case create_reservation(cs.changes) do
        {:ok, reservation} -> {reservation, event}
        {:error, error} -> Repo.rollback(error)
      end
    end)
  end

  def join_waitlist(attrs) do
    result = transaction(fn ->
      cs = WaitlistEntry.changeset(attrs)
      unless cs.valid?, do: Repo.rollback(:invalid)
      event = Repo.get(Event, cs.changes.event_id)
      unless event && event.active, do: Repo.rollback(:closed)
      unless event.waitlist_enabled, do: Repo.rollback(:waitlist_disabled)
      expires = waitlist_deadline(event.datetime, Ecto.Changeset.get_field(cs, :notice_minutes))
      now = waitlist_now()
      unless NaiveDateTime.after?(expires, now), do: Repo.rollback(:closed)
      if cs.changes.seats > event.total_seats, do: Repo.rollback(:invalid)
      if cs.changes.seats <= public_availability(event), do: Repo.rollback(:available)
      Repo.delete_all(from w in WaitlistEntry, where: w.event_id == ^event.id and w.expires_at <= ^now)

      entry_changeset = Ecto.Changeset.change(cs, expires_at: expires)

      case Repo.insert(entry_changeset) do
        {:ok, entry} -> {entry, event}
        {:error, _} -> Repo.rollback(:invalid)
      end
    end)

    notify_waitlist(result, &ReservationEmail.waitlist/2)
  end

  def promote_waitlist(event_id, entry_id) do
    result = transaction(fn ->
      event = Repo.get!(Event, event_id)
      entry_id =
        case Ecto.Type.cast(:id, entry_id) do
          {:ok, id} -> id
          :error -> Repo.rollback(:unavailable)
        end
      entry = Repo.one(from entry in active_waitlist(event.id), where: entry.id == ^entry_id)

      unless event.active && NaiveDateTime.after?(event.datetime, waitlist_now()) &&
               entry &&
               entry.seats <= event.total_seats - get_reservation_count(event.id),
        do: Repo.rollback(:unavailable)

      attrs = Map.take(entry, [:event_id, :name, :seats, :contact, :comment])
      attrs = if entry.balcony_ok, do: Map.put(attrs, :internal_comment, "Guest accepts balcony seating."), else: attrs

      case create_reservation(attrs) do
        {:ok, reservation} ->
          Repo.delete!(entry)
          {reservation, event}
        {:error, reason} -> Repo.rollback(reason)
      end
    end)

    notify_waitlist(result, &ReservationEmail.confirmation/2)
  end

  defp notify_waitlist({:ok, {record, event}}, email) do
    case Mailer.deliver(email.(record, event)) do
      {:ok, _} -> {:ok, record}
      {:error, _} -> {:mail_failed, record}
    end
  end

  defp notify_waitlist(error, _email), do: error

  def remove_waitlist_entry(event_id, entry_id) do
    with {:ok, event_id} <- Ecto.Type.cast(:id, event_id),
         {:ok, entry_id} <- Ecto.Type.cast(:id, entry_id),
         {1, _} <- Repo.delete_all(from entry in WaitlistEntry,
           where: entry.event_id == ^event_id and entry.id == ^entry_id) do
      :ok
    else
      _ -> {:error, :unavailable}
    end
  end

  @doc """
  Returns the list of reservations.

  ## Examples

      iex> list_reservations()
      [%Reservation{}, ...]

  """
  def list_reservations do
    Reservation |> with_group_number() |> Repo.all()
  end

  @doc """
  Gets a single reservation.

  Raises `Ecto.NoResultsError` if the Reservation does not exist.

  ## Examples

      iex> get_reservation!(123)
      %Reservation{}

      iex> get_reservation!(456)
      ** (Ecto.NoResultsError)

  """
  def get_reservation!(id), do: Repo.get!(Reservation, id)

  @doc """
  Creates a reservation.

  ## Examples

      iex> create_reservation(%{field: value})
      {:ok, %Reservation{}}

      iex> create_reservation(%{field: bad_value})
      {:error, %Ecto.Changeset{}}

  """
  def create_reservation(attrs \\ %{}) do
    input_changeset = validate_reservation_input(attrs)

    if input_changeset.valid? do
      attrs = ensure_atom_keys(attrs)
      event_id = normalize_id(attrs[:event_id])

      attrs =
        attrs
        |> Map.put(:code, get_next_code(event_id))
        |> Map.put(:prio, get_next_prio(event_id))
        |> Map.put(:token, gen_access_token())
        |> Map.put_new(:internal_comment, "")

      status =
        case Ecto.Changeset.get_field(input_changeset, :comment) do
          comment when is_binary(comment) -> if String.trim(comment) == "", do: :untracked, else: :open
          _ -> :untracked
        end

      %Reservation{follow_up_status: status}
      |> Reservation.changeset(attrs)
      |> Repo.insert()
    else
      {:error, input_changeset}
    end
  end

  @doc """
  Updates a reservation.

  ## Examples

      iex> update_reservation(reservation, %{field: new_value})
      {:ok, %Reservation{}}

      iex> update_reservation(reservation, %{field: bad_value})
      {:error, %Ecto.Changeset{}}

  """
  def update_reservation(%Reservation{} = reservation, attrs, opts \\ []) do
    transaction(fn ->
      reservation = Repo.get!(Reservation, reservation.id)
      changeset = Reservation.changeset(reservation, ensure_atom_keys(attrs))
      with true <- changeset.valid?,
           %Event{} = destination <- Repo.get(Event, Ecto.Changeset.get_field(changeset, :event_id)) do
        previous = if destination.id == reservation.event_id, do: reservation.seats, else: 0
        requested = Ecto.Changeset.get_field(changeset, :seats)
        if requested > previous && get_reservation_count(destination.id) + requested - previous > destination.total_seats do
          Repo.rollback(Ecto.Changeset.add_error(changeset, :seats, "exceeds capacity", validation: :capacity))
        end
      end
      group_id = reservation.reservation_group_id

      changeset =
        cond do
          group_id && Ecto.Changeset.changed?(changeset, :event_id) ->
            Ecto.Changeset.add_error(changeset, :event_id, "remove this booking from its seating group first")

          Ecto.Changeset.get_field(changeset, :seats) == 0 ->
            changeset
            |> Ecto.Changeset.put_change(:prio, 0)
            |> Ecto.Changeset.put_change(:reservation_group_id, nil)

          group_id && Ecto.Changeset.changed?(changeset, :prio) ->
            Ecto.Changeset.add_error(changeset, :prio, "set the priority on the seating group page")

          true ->
            changeset
        end

      case Repo.update(changeset) do
        {:ok, updated} ->
          if group_id && is_nil(updated.reservation_group_id), do: dissolve_small_group(group_id)

          if Keyword.get(opts, :complete_follow_up, false) do
            case set_follow_up_status(updated, :done) do
              :ok ->
                %{updated | follow_up_status: :done}

              {:error, :unavailable} ->
                changeset
                |> Ecto.Changeset.add_error(:seats, "Only active reservations with a follow-up can be marked done.")
                |> Repo.rollback()
            end
          else
            updated
          end

        {:error, changeset} ->
          Repo.rollback(changeset)
      end
    end)
  end

  def set_follow_up_status(%Reservation{id: id}, status) when status in [:open, :done] do
    allowed = if status == :open, do: [:untracked, :open, :done], else: [:open, :done]

    query =
      from r in Reservation,
        where: r.id == ^id and r.seats > 0 and r.follow_up_status in ^allowed

    # The allocation freshness check uses updated_at. A follow-up alone does not affect seating.
    case Repo.update_all(query, set: [follow_up_status: status]) do
      {1, _} -> :ok
      {0, _} -> {:error, :unavailable}
    end
  end

  @doc """
  Deletes a reservation.

  ## Examples

      iex> delete_reservation(reservation)
      {:ok, %Reservation{}}

      iex> delete_reservation(reservation)
      {:error, %Ecto.Changeset{}}

  """
  def delete_reservation(%Reservation{} = reservation) do
    transaction(fn ->
      current = Repo.get!(Reservation, reservation.id)

      case Repo.delete(current) do
        {:ok, deleted} ->
          if deleted.reservation_group_id, do: dissolve_small_group(deleted.reservation_group_id)
          deleted

        {:error, changeset} ->
          Repo.rollback(changeset)
      end
    end)
  end

  @doc """
  Returns an `%Ecto.Changeset{}` for tracking reservation changes.

  ## Examples

      iex> change_reservation(reservation)
      %Ecto.Changeset{data: %Reservation{}}

  """
  def change_reservation(%Reservation{} = reservation, attrs \\ %{}) do
    Reservation.changeset(reservation, attrs)
  end

  def get_reservation_by_code(code) do
    query =
      from r in Reservation,
        where: r.code == ^code

    Repo.one(query)
  end

  defp get_next_code(event_id) do
    event = Events.get_event!(event_id)

    query =
      from r in Reservation,
        where: r.event_id == ^event_id,
        select: count(r.id) |> coalesce(0)

    next_num = Repo.one(query) + 1
    code = event.code <> String.pad_leading(Integer.to_string(next_num), 3, "0")
    check_next_codes(code, event.code, next_num)
  end

  defp check_next_codes(code, event_code, next_num) do
    if get_reservation_by_code(code) do
      # Code exists, this shouldn't happen with sequential numbering, but handle it
      # by trying the next number
      new_num = next_num + 1
      new_code = event_code <> String.pad_leading(Integer.to_string(new_num), 4, "0")
      check_next_codes(new_code, event_code, new_num)
    else
      code
    end
  end

  defp get_next_prio(event_id) do
    query =
      from r in Reservation,
        where: r.event_id == ^event_id and r.prio != 0,
        select: min(r.prio) |> coalesce(1000)

    Repo.one(query) - 5
  end

  defp gen_access_token() do
    :crypto.strong_rand_bytes(32)
    |> Base.encode64()
    |> binary_part(0, 32)
  end

  def get_reservation_count(event_id) do
    query =
      from r in Reservation,
        where: r.event_id == ^event_id,
        select: sum(r.seats) |> coalesce(0)

    Repo.one(query)
  end

  def get_reservation_count() do
    query =
      from r in Reservation,
        select: {r.event_id, sum(r.seats) |> coalesce(0)},
        group_by: r.event_id

    Repo.all(query)
  end

  def get_reservations_by_event(event_id) do
    query =
      from r in Reservation,
        where: r.event_id == ^event_id,
        order_by: [desc: r.prio]

    query |> with_group_number() |> Repo.all()
  end

  def list_reservations_for_overview(event_id, search, todo_only \\ false)

  def list_reservations_for_overview(nil, search, todo_only) do
    Reservation
    |> maybe_filter_follow_ups(todo_only)
    |> with_group_number()
    |> Repo.all()
    |> search_reservations(search)
    |> Repo.preload(:event)
  end

  def list_reservations_for_overview(event_id, search, todo_only) do
    from(r in Reservation, where: r.event_id == ^event_id, order_by: [desc: r.prio])
    |> maybe_filter_follow_ups(todo_only)
    |> with_group_number()
    |> Repo.all()
    |> search_reservations(search)
  end

  def count_open_follow_ups(event_id) do
    query = if is_nil(event_id), do: Reservation, else: from(r in Reservation, where: r.event_id == ^event_id)

    query
    |> maybe_filter_follow_ups(true)
    |> Repo.aggregate(:count)
  end

  defp maybe_filter_follow_ups(query, false), do: query

  defp maybe_filter_follow_ups(query, true) do
    from r in query, where: r.seats > 0 and r.follow_up_status == :open
  end

  defp search_reservations(reservations, ""), do: reservations

  defp search_reservations(reservations, search) do
    query = String.downcase(search)

    Enum.filter(reservations, fn reservation ->
      fields = [
        reservation.name,
        reservation.code,
        reservation.contact,
        reservation.comment,
        reservation.internal_comment
      ]

      Enum.any?(fields, fn field ->
        is_binary(field) && String.contains?(String.downcase(field), query)
      end)
    end)
  end

  def list_reservation_groups(event_id) do
    Repo.all(from g in ReservationGroup, where: g.event_id == ^event_id, order_by: g.number)
  end

  def list_group_summaries(event_id \\ nil) do
    query =
      from g in ReservationGroup,
        join: e in assoc(g, :event),
        join: r in assoc(g, :reservations),
        where: r.seats > 0,
        group_by: [g.id, g.number, e.id, e.code, e.datetime],
        order_by: [e.datetime, e.id, g.number],
        select: %{
          id: g.id,
          number: g.number,
          event_id: e.id,
          event_code: e.code,
          event_datetime: e.datetime,
          bookings: count(r.id),
          seats: sum(r.seats),
          priority: min(r.prio)
        }

    query = if is_nil(event_id), do: query, else: from(g in query, where: g.event_id == ^event_id)
    Repo.all(query)
  end

  def get_reservation_group(event_id, id) do
    Repo.get_by(ReservationGroup, event_id: event_id, id: id)
  end

  def review_group(event, group, ids) do
    with {:ok, ids} <- parse_member_ids(ids),
         {:ok, current} <- current_group_members(event, group),
         {:ok, selected} <- selected_group_members(event, group, ids) do
      current_ids = MapSet.new(current, & &1.id)
      selected_ids = MapSet.new(selected, & &1.id)
      added = Enum.any?(selected, &(not MapSet.member?(current_ids, &1.id)))
      dissolving = length(selected) < 2

      if dissolving && is_nil(group) do
        {:error, :too_few}
      else
        priority = if added && !dissolving, do: weighted_priority(selected)

        {:ok,
         %{
           selected: selected,
           removed: Enum.reject(current, &MapSet.member?(selected_ids, &1.id)),
           dissolving: dissolving,
           priority: priority || (List.first(selected) && hd(selected).prio),
           snapshot: {member_snapshot(current), member_snapshot(selected)},
           seats: Enum.sum_by(selected, & &1.seats)
         }}
      end
    end
  end

  def save_group(event, group, ids, snapshot) do
    transaction(fn ->
      case review_group(event, group, ids) do
        {:ok, %{snapshot: ^snapshot} = review} -> save_reviewed_group(event, group, review)
        _ -> Repo.rollback(:stale)
      end
    end)
  end

  def set_group_priority(event, group, value) do
    with {priority, ""} <- Integer.parse(if(is_binary(value), do: value, else: "")),
         true <- priority >= -9_223_372_036_854_775_808 and priority <= 9_223_372_036_854_775_807 do
      transaction(fn ->
        case current_group_members(event, group) do
          {:ok, members} ->
            update_members(members, prio: priority)
            group

          {:error, reason} ->
            Repo.rollback(reason)
        end
      end)
    else
      _ -> {:error, :invalid_priority}
    end
  end

  def delete_group(event, group) do
    transaction(fn ->
      case current_group_members(event, group) do
        {:ok, members} ->
          update_members(members, reservation_group_id: nil)
          Repo.delete!(group)

        {:error, reason} ->
          Repo.rollback(reason)
      end
    end)
  end

  defp save_reviewed_group(event, group, %{dissolving: true}) do
    {:ok, members} = current_group_members(event, group)
    update_members(members, reservation_group_id: nil)
    Repo.delete!(group)
    :dissolved
  end

  defp save_reviewed_group(event, group, review) do
    group = group || insert_group(event)
    update_members(review.removed, reservation_group_id: nil)

    update_members(review.selected,
      reservation_group_id: group.id,
      prio: review.priority
    )

    group
  end

  defp insert_group(event) do
    {1, _} =
      Repo.update_all(from(e in Event, where: e.id == ^event.id), inc: [last_group_number: 1])

    number = Repo.get!(Event, event.id).last_group_number
    Repo.insert!(%ReservationGroup{event_id: event.id, number: number})
  end

  defp dissolve_small_group(group_id) do
    members = group_members(group_id)

    if length(members) < 2 do
      update_members(members, reservation_group_id: nil)
      Repo.delete!(Repo.get!(ReservationGroup, group_id))
    end
  end

  defp current_group_members(_event, nil), do: {:ok, []}

  defp current_group_members(event, group) do
    if get_reservation_group(event.id, group.id) do
      {:ok, group_members(group.id)}
    else
      {:error, :stale}
    end
  end

  defp group_members(group_id) do
    Repo.all(from r in Reservation, where: r.reservation_group_id == ^group_id, order_by: r.id)
  end

  defp selected_group_members(event, group, ids) do
    group_id = group && group.id

    members =
      Repo.all(
        from r in Reservation,
          where: r.event_id == ^event.id and r.seats > 0 and r.id in ^ids,
          order_by: r.id
      )

    if length(members) == length(ids) &&
         Enum.all?(members, &(is_nil(&1.reservation_group_id) || &1.reservation_group_id == group_id)) do
      {:ok, members}
    else
      {:error, :invalid_selection}
    end
  end

  defp parse_member_ids(ids) when is_list(ids) do
    Enum.reduce_while(ids, {:ok, []}, fn id, {:ok, parsed} ->
      case Integer.parse(if(is_binary(id), do: id, else: "")) do
        {value, ""} when value > 0 and value <= 9_223_372_036_854_775_807 ->
          {:cont, {:ok, [value | parsed]}}

        _ ->
          {:halt, {:error, :invalid_selection}}
      end
    end)
    |> case do
      {:ok, parsed} -> {:ok, Enum.uniq(parsed)}
      error -> error
    end
  end

  defp parse_member_ids(_), do: {:error, :invalid_selection}

  defp member_snapshot(members) do
    Enum.map(members, &{&1.id, &1.reservation_group_id, &1.seats, &1.prio})
  end

  defp weighted_priority(members) do
    seats = Enum.sum_by(members, & &1.seats)
    weighted = Enum.sum_by(members, &(&1.seats * &1.prio))
    rounded = div(abs(weighted) + div(seats, 2), seats)
    if weighted < 0, do: -rounded, else: rounded
  end

  defp update_members(members, attrs) do
    ids = Enum.map(members, & &1.id)
    timestamp = NaiveDateTime.utc_now() |> NaiveDateTime.truncate(:second)
    Repo.update_all(from(r in Reservation, where: r.id in ^ids), set: [updated_at: timestamp] ++ attrs)
  end

  defp with_group_number(query) do
    from r in query,
      left_join: g in ReservationGroup, on: g.id == r.reservation_group_id,
      select_merge: %{group: g.number}
  end

  defp transaction(fun), do: Repo.transaction(fun, mode: :immediate)

  defp validate_reservation_input(attrs) do
    %Reservation{}
    |> Ecto.Changeset.cast(attrs, [
      :name,
      :contact,
      :event_id,
      :seats,
      :comment,
      :preferred_row
    ])
    |> Ecto.Changeset.validate_required([
      :name,
      :contact,
      :event_id,
      :seats
    ])
  end

  defp normalize_id(nil), do: nil
  defp normalize_id(id) when is_integer(id), do: id

  defp normalize_id(id) when is_binary(id) do
    if id == "", do: nil, else: String.to_integer(id)
  end

  defp ensure_atom_keys(attrs) do
    fields = Reservation.__schema__(:fields) -- [:id, :reservation_group_id, :follow_up_status, :inserted_at, :updated_at]

    Map.new(for field <- fields, key <- [Atom.to_string(field), field], Map.has_key?(attrs, key) do
      {field, Map.fetch!(attrs, key)}
    end)
  end
end
