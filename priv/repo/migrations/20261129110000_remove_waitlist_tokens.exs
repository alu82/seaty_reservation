defmodule SeatyReservation.Repo.Migrations.RemoveWaitlistTokens do
  use Ecto.Migration

  def up do
    drop index(:waitlist_entries, [:token])

    alter table(:waitlist_entries) do
      remove :token
    end
  end

  def down do
    alter table(:waitlist_entries) do
      add :token, :string, null: false, default: ""
    end

    execute "UPDATE waitlist_entries SET token = lower(hex(randomblob(32)))"
    create unique_index(:waitlist_entries, [:token])
  end
end
