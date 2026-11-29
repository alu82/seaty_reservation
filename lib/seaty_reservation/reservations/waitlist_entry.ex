defmodule SeatyReservation.Reservations.WaitlistEntry do
  use Ecto.Schema
  import Ecto.Changeset

  schema "waitlist_entries" do
    belongs_to :event, SeatyReservation.Events.Event
    field :name, :string
    field :contact, :string
    field :seats, :integer
    field :comment, :string
    field :balcony_ok, :boolean, default: false
    field :notice_minutes, :integer, virtual: true
    field :expires_at, :naive_datetime
    timestamps()
  end

  def changeset(attrs) do
    %__MODULE__{}
    |> cast(attrs, [:event_id, :name, :contact, :seats, :comment, :notice_minutes, :balcony_ok])
    |> validate_required([:event_id, :name, :contact, :seats, :notice_minutes, :balcony_ok])
    |> validate_number(:seats, greater_than: 0, less_than_or_equal_to: 20)
    |> validate_inclusion(:notice_minutes, [30, 1_440, 2_880, 4_320, 10_080])
    |> update_change(:contact, &(&1 |> String.trim() |> String.downcase()))
    |> validate_format(:contact, ~r/^[^\s@]+@[^\s@]+$/)
  end
end
