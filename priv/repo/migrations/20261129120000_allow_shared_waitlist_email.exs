defmodule SeatyReservation.Repo.Migrations.AllowSharedWaitlistEmail do
  use Ecto.Migration

  def change do
    drop unique_index(:waitlist_entries, [:event_id, :contact])
    create index(:waitlist_entries, [:event_id])
  end
end
