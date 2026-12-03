defmodule SeatyReservation.Release do
  @app :seaty_reservation

  def migrate do
    load_app()

    for repo <- repos() do
      Ecto.Migrator.with_repo(repo, fn repo ->
        Ecto.Migrator.run(repo, :up, all: true)
      end)
    end
  end

  def create_first_admin do
    load_app()

    email = System.fetch_env!("SY_ADMIN_EMAIL")

    case SeatyReservation.Users.bootstrap_admin(email) do
      {:ok, :already_exists} -> IO.puts("An admin account already exists. Skipping creation.")
      {:ok, _user} -> IO.puts("Admin account created. Request an email code to sign in.")
      {:error, changeset} -> raise "Admin account creation failed: #{inspect(changeset.errors)}"
    end
  end

  defp repos do
    Application.fetch_env!(@app, :ecto_repos)
  end

  defp load_app do
    Application.ensure_all_started(@app)
  end
end
