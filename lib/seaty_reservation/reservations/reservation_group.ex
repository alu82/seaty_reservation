defmodule SeatyReservation.Reservations.ReservationGroup do
  use Ecto.Schema

  schema "reservation_groups" do
    field :number, :integer
    belongs_to :event, SeatyReservation.Events.Event
    has_many :reservations, SeatyReservation.Reservations.Reservation

    timestamps()
  end
end
