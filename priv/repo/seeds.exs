# Development fixtures. Re-running mix setup preserves existing sample events.
alias SeatyReservation.{Events, Productions}

production =
  Enum.find(Productions.list_productions(), &(&1.name == "Development")) ||
    case Productions.create_production(%{name: "Development"}) do
      {:ok, production} -> production
      {:error, changeset} -> raise Ecto.InvalidChangesetError, changeset: changeset
    end

existing_codes =
  Events.list_events()
  |> Enum.filter(&(&1.production_id == production.id))
  |> Enum.map(& &1.code)

for day <- 1..6 do
  code = "DEV#{day}"

  unless code in existing_codes do
    datetime =
      Date.utc_today()
      |> Date.add(day)
      |> NaiveDateTime.new!(~T[20:00:00])

    case Events.create_event(%{
           datetime: datetime,
           total_seats: 191,
           active: true,
           production_id: production.id,
           code: code
         }) do
      {:ok, _event} -> IO.puts("Created development event #{code}")
      {:error, changeset} -> raise Ecto.InvalidChangesetError, changeset: changeset
    end
  end
end
