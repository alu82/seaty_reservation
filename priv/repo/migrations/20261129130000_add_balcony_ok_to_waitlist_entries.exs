defmodule SeatyReservation.Repo.Migrations.AddBalconyOkToWaitlistEntries do
  use Ecto.Migration

  def change do
    alter table(:waitlist_entries) do
      add :balcony_ok, :boolean, default: false, null: false
    end
  end
end
