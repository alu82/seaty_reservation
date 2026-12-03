defmodule SeatyReservation.EmailCodeMigrationTest do
  use ExUnit.Case

  alias SeatyReservation.{Repo, Users}
  alias SeatyReservation.Users.UserToken

  @cutover 20261203090000

  @tag :tmp_dir
  test "upgrades a password-era database in place and invalidates its tokens", %{tmp_dir: dir} do
    {:ok, repo} =
      Repo.start_link(
        name: nil,
        database: Path.join(dir, "upgrade.db"),
        pool: DBConnection.ConnectionPool
      )

    Repo.put_dynamic_repo(repo)

    try do
      Ecto.Migrator.run(Repo, :up, to: @cutover - 1, log: false)

      Repo.query!("""
      INSERT INTO users (id, email, hashed_password, role, confirmed_at, inserted_at, updated_at)
      VALUES (41, 'staff@example.com', 'old-hash', 'editor',
        '2026-11-30 12:00:00', '2026-11-30 12:00:00', '2026-11-30 12:00:00')
      """)

      for context <- ["session", "reset_password", "confirm", "change:staff@example.com"] do
        Repo.insert!(%UserToken{user_id: 41, context: context, token: :crypto.strong_rand_bytes(32)})
      end

      assert [@cutover] = Ecto.Migrator.run(Repo, :up, all: true, log: false)
      %{rows: columns} = Repo.query!("PRAGMA table_info(users)")
      refute Enum.any?(columns, fn [_, name | _] -> name == "hashed_password" end)

      assert %{email: "staff@example.com", role: :editor, confirmed_at: ~N[2026-11-30 12:00:00]} =
               Users.get_user!(41)

      assert Repo.query!("PRAGMA foreign_key_check").rows == []
      assert Repo.all(UserToken) == []
      assert {:ok, %{role: :admin}} = Users.bootstrap_admin("admin@example.com")
    after
      Repo.put_dynamic_repo(Repo)
      Supervisor.stop(repo)
    end
  end
end
