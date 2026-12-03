defmodule SeatyReservation.Repo.Migrations.ReplacePasswordsWithSignInCodes do
  use Ecto.Migration

  def up do
    create table(:user_sign_in_codes) do
      add :user_id, references(:users, on_delete: :delete_all), null: false
      add :browser_binding, :binary, null: false
      add :digest, :binary
      add :attempts, :integer, null: false, default: 0

      timestamps(updated_at: false)
    end

    create index(:user_sign_in_codes, [:user_id, :inserted_at])
    create index(:user_sign_in_codes, [:inserted_at])

    execute "DELETE FROM users_tokens"
    alter table(:users) do
      remove :hashed_password
    end
  end

  def down do
    raise "Restore the pre-cutover SQLite backup to return to password authentication"
  end
end
