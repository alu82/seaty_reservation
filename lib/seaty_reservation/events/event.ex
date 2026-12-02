defmodule SeatyReservation.Events.Event do
  use Ecto.Schema
  import Ecto.Changeset

  schema "events" do
    field :active, :boolean, default: false
    field :waitlist_enabled, :boolean, default: true
    field :datetime, :naive_datetime
    field :total_seats, :integer
    field :code, :string
    field :last_group_number, :integer, default: 0
    belongs_to :production, SeatyReservation.Productions.Production
    has_many :reservations, SeatyReservation.Reservations.Reservation, on_delete: :delete_all

    timestamps()
  end

  @doc false
  def changeset(event, attrs) do
    event
    |> cast(attrs, [:datetime, :total_seats, :active, :production_id, :code, :waitlist_enabled])
    |> validate_required([:datetime, :total_seats, :active, :production_id, :code, :waitlist_enabled])
  end
end
