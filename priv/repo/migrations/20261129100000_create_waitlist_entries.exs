defmodule SeatyReservation.Repo.Migrations.CreateWaitlistEntries do
  use Ecto.Migration

  def change do
    create table(:waitlist_entries) do
      add :event_id, references(:events, on_delete: :delete_all), null: false
      add :name, :string, null: false
      add :contact, :string, null: false
      add :seats, :integer, null: false
      add :comment, :text
      add :expires_at, :naive_datetime, null: false
      add :token, :string, null: false
      timestamps()
    end

    create unique_index(:waitlist_entries, [:event_id, :contact])
    create unique_index(:waitlist_entries, [:token])
  end
end
