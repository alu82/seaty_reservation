defmodule SeatyReservation.Repo.Migrations.AddWaitlistEnabledToEvents do
  use Ecto.Migration

  def change do
    alter table(:events) do
      add :waitlist_enabled, :boolean, default: true, null: false
    end
  end
end
