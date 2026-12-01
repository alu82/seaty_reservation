defmodule SeatyReservation.Events do
  @moduledoc """
  The Events context.
  """

  import Ecto.Query, warn: false
  alias SeatyReservation.Repo

  alias SeatyReservation.Events.Event

  @doc """
  Returns the list of events.

  Pass a production to limit the list to its events.

  ## Examples

      iex> list_events()
      [%Event{}, ...]

  """
  def list_events(production \\ nil) do
    events = if production, do: Ecto.assoc(production, :events), else: Event
    Repo.all(from e in events, preload: [:production], order_by: e.datetime)
  end

  @doc """
  Gets a single event.

  Raises `Ecto.NoResultsError` if the Event does not exist.

  ## Examples

      iex> get_event!(123)
      %Event{}

      iex> get_event!(456)
      ** (Ecto.NoResultsError)

  """
  def get_event!(id, opts \\ []) do
    preload = Keyword.get(opts, :preload, [])
    Repo.get!(Event, id) |> Repo.preload(preload)
  end

  @doc """
  Creates a event.

  ## Examples

      iex> create_event(%{field: value})
      {:ok, %Event{}}

      iex> create_event(%{field: bad_value})
      {:error, %Ecto.Changeset{}}

  """
  def create_event(attrs \\ %{}) do
    %Event{}
    |> Event.changeset(attrs)
    |> Repo.insert()
  end

  @doc """
  Updates a event.

  ## Examples

      iex> update_event(event, %{field: new_value})
      {:ok, %Event{}}

      iex> update_event(event, %{field: bad_value})
      {:error, %Ecto.Changeset{}}

  """
  def update_event(%Event{} = event, attrs) do
    event
    |> Event.changeset(attrs)
    |> Repo.update()
  end

  @doc """
  Deletes a event.

  ## Examples

      iex> delete_event(event)
      {:ok, %Event{}}

      iex> delete_event(event)
      {:error, %Ecto.Changeset{}}

  """
  def delete_event(%Event{} = event) do
    Repo.delete(event)
  end

  @doc """
  Returns an `%Ecto.Changeset{}` for tracking event changes.

  ## Examples

      iex> change_event(event)
      %Ecto.Changeset{data: %Event{}}

  """
  def change_event(%Event{} = event, attrs \\ %{}) do
    Event.changeset(event, attrs)
  end

  def get_all_future(opts \\ []) do
    one_hour_ago = NaiveDateTime.utc_now() |> NaiveDateTime.add(-3600, :second)
    preload = Keyword.get(opts, :preload, [])

    query =
      from e in Event,
        where: e.datetime > ^one_hour_ago,
        preload: ^preload,
        order_by: e.datetime

    Repo.all(query)
  end
end
