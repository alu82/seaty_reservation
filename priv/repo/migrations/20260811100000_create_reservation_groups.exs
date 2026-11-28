defmodule SeatyReservation.Repo.Migrations.CreateReservationGroups do
  use Ecto.Migration

  def up do
    alter table(:events) do
      add :last_group_number, :integer, null: false, default: 0
    end

    create table(:reservation_groups) do
      add :event_id, references(:events, on_delete: :delete_all), null: false
      add :number, :integer, null: false
      timestamps()
    end

    create unique_index(:reservation_groups, [:event_id, :number])

    alter table(:reservations) do
      add :reservation_group_id, references(:reservation_groups, on_delete: :nilify_all)
    end

    create index(:reservations, [:reservation_group_id])

    execute """
    UPDATE events
    SET last_group_number = MAX(0, COALESCE((
      SELECT MAX(r."group") FROM reservations r WHERE r.event_id = events.id
    ), 0))
    """

    execute """
    INSERT INTO reservation_groups (event_id, number, inserted_at, updated_at)
    SELECT r.event_id, r."group", CURRENT_TIMESTAMP, CURRENT_TIMESTAMP
    FROM reservations r JOIN events e ON e.id = r.event_id
    WHERE r."group" IS NOT NULL AND r.seats > 0
    GROUP BY r.event_id, r."group"
    HAVING COUNT(*) >= 2
    """

    execute """
    UPDATE reservations
    SET reservation_group_id = (
      SELECT g.id FROM reservation_groups g
      WHERE g.event_id = reservations.event_id AND g.number = reservations."group"
    )
    WHERE seats > 0 AND "group" IS NOT NULL
    """

    execute """
    WITH priorities AS MATERIALIZED (
      SELECT reservation_group_id AS id,
             ROUND(SUM(1.0 * seats * prio) / SUM(seats)) AS priority
      FROM reservations WHERE reservation_group_id IS NOT NULL
      GROUP BY reservation_group_id
      HAVING MIN(prio) <> MAX(prio)
    )
    UPDATE reservations
    SET prio = (SELECT priority FROM priorities WHERE id = reservation_group_id),
        updated_at = CURRENT_TIMESTAMP
    WHERE reservation_group_id IN (SELECT id FROM priorities)
    """

    alter table(:reservations) do
      remove :group
    end
  end

  def down do
    alter table(:reservations) do
      add :group, :integer
    end

    execute """
    UPDATE reservations SET "group" = (
      SELECT number FROM reservation_groups WHERE id = reservations.reservation_group_id
    )
    """

    drop index(:reservations, [:reservation_group_id])

    alter table(:reservations) do
      remove :reservation_group_id
    end

    drop table(:reservation_groups)

    alter table(:events) do
      remove :last_group_number
    end
  end
end
