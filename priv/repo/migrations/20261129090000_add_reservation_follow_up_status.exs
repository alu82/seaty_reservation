defmodule SeatyReservation.Repo.Migrations.AddReservationFollowUpStatus do
  use Ecto.Migration

  def change do
    alter table(:reservations) do
      add :follow_up_status, :string, null: false, default: "untracked"
    end
  end
end
