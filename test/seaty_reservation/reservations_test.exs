defmodule SeatyReservation.ReservationsTest do
  use SeatyReservation.DataCase

  alias SeatyReservation.Reservations

  describe "reservations" do
    alias SeatyReservation.Reservations.Reservation

    import SeatyReservation.ReservationsFixtures
    import SeatyReservation.EventsFixtures

    @invalid_attrs %{
      code: nil,
      name: nil,
      comment: nil,
      prio: nil,
      contact: nil,
      preferred_row: nil
    }

    test "list_reservations/0 returns all reservations" do
      reservation = reservation_fixture()
      assert Reservations.list_reservations() == [reservation]
    end

    test "list_reservations_for_production/1 scopes events and preserves cancellations and groups" do
      production = SeatyReservation.ProductionsFixtures.production_fixture()
      first = event_fixture(%{production_id: production.id})
      second = event_fixture(%{production_id: production.id})
      one = reservation_fixture(%{"event_id" => first.id})
      two = reservation_fixture(%{"event_id" => first.id})
      cancelled = reservation_fixture(%{"event_id" => second.id})
      SeatyReservation.Repo.update!(Ecto.Changeset.change(cancelled,
        seats: 0, prio: 0, internal_comment: "storniert"))
      group = SeatyReservation.Repo.insert!(%Reservations.ReservationGroup{
        event_id: first.id, number: 7
      })
      for reservation <- [one, two] do
        SeatyReservation.Repo.update!(Ecto.Changeset.change(reservation,
          reservation_group_id: group.id))
      end
      reservation_fixture()

      reservations = Reservations.list_reservations_for_production(production.id)
      assert Enum.sort(Enum.map(reservations, & &1.id)) == Enum.sort([one.id, two.id, cancelled.id])
      assert Enum.all?(Enum.filter(reservations, &(&1.id in [one.id, two.id])), &(&1.group == 7))
      assert Enum.find(reservations, &(&1.id == cancelled.id)).seats == 0

      empty = SeatyReservation.ProductionsFixtures.production_fixture()
      assert Reservations.list_reservations_for_production(empty.id) == []
    end

    test "get_reservation!/1 returns the reservation with given id" do
      reservation = reservation_fixture()
      assert Reservations.get_reservation!(reservation.id) == reservation
    end

    test "create_reservation/1 with valid data creates a reservation" do
      event = event_fixture()

      valid_attrs = %{
        "event_id" => Integer.to_string(event.id),
        "name" => "some name",
        "seats" => "2",
        "comment" => "some comment",
        "contact" => "some contact",
        "preferred_row" => "some preferred_row"
      }

      assert {:ok, %Reservation{} = reservation} = Reservations.create_reservation(valid_attrs)
      assert reservation.event_id == 1
      assert reservation.name == "some name"
      assert reservation.comment == "some comment"
      assert reservation.contact == "some contact"
      assert reservation.preferred_row == "some preferred_row"
      assert reservation.code != nil
      assert reservation.prio != nil
      assert reservation.token != nil
    end

    test "create_reservation/1 generates code with event code prefix" do
      event = event_fixture(%{code: "ABC"})

      valid_attrs = %{
        "event_id" => Integer.to_string(event.id),
        "name" => "some name",
        "seats" => "2",
        "contact" => "test@example.com"
      }

      assert {:ok, %Reservation{} = reservation} = Reservations.create_reservation(valid_attrs)
      assert String.starts_with?(reservation.code, "ABC")
      # ABC + 001 (3 digits)
      assert String.length(reservation.code) == 6
    end

    test "create_reservation/1 generates sequential codes" do
      event = event_fixture(%{code: "XYZ"})

      # Create first reservation
      attrs1 = %{
        "event_id" => Integer.to_string(event.id),
        "name" => "name1",
        "seats" => "1",
        "contact" => "contact1@example.com"
      }

      assert {:ok, %Reservation{code: code1}} = Reservations.create_reservation(attrs1)

      # Create second reservation
      attrs2 = %{
        "event_id" => Integer.to_string(event.id),
        "name" => "name2",
        "seats" => "1",
        "contact" => "contact2@example.com"
      }

      assert {:ok, %Reservation{code: code2}} = Reservations.create_reservation(attrs2)

      # Verify codes are sequential
      assert code1 == "XYZ001"
      assert code2 == "XYZ002"
    end

    test "create_reservation/1 with invalid data returns error changeset" do
      assert {:error, %Ecto.Changeset{}} = Reservations.create_reservation(@invalid_attrs)
    end

    test "update_reservation/2 with valid data updates the reservation" do
      reservation = reservation_fixture()

      update_attrs = %{
        code: "some updated code",
        name: "some updated name",
        comment: "some updated comment",
        prio: 43,
        contact: "some updated contact",
        preferred_row: "some updated preferred_row"
      }

      assert {:ok, %Reservation{} = reservation} =
               Reservations.update_reservation(reservation, update_attrs)

      assert reservation.code == "some updated code"
      assert reservation.name == "some updated name"
      assert reservation.comment == "some updated comment"
      assert reservation.prio == 43
      assert reservation.contact == "some updated contact"
      assert reservation.preferred_row == "some updated preferred_row"
    end

    test "update_reservation/2 with invalid data returns error changeset" do
      reservation = reservation_fixture()

      assert {:error, %Ecto.Changeset{}} =
               Reservations.update_reservation(reservation, @invalid_attrs)

      assert reservation == Reservations.get_reservation!(reservation.id)
    end

    test "delete_reservation/1 deletes the reservation" do
      reservation = reservation_fixture()
      assert {:ok, %Reservation{}} = Reservations.delete_reservation(reservation)
      assert_raise Ecto.NoResultsError, fn -> Reservations.get_reservation!(reservation.id) end
    end

    test "change_reservation/1 returns a reservation changeset" do
      reservation = reservation_fixture()
      assert %Ecto.Changeset{} = Reservations.change_reservation(reservation)
    end
  end
end
