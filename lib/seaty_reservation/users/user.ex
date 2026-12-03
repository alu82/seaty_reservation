defmodule SeatyReservation.Users.User do
  use Ecto.Schema
  import Ecto.Changeset

  @staff_roles [:reader, :editor, :admin]

  schema "users" do
    field :email, :string
    field :confirmed_at, :naive_datetime
    field :role, Ecto.Enum, values: [:user | @staff_roles], default: :user

    timestamps()
  end

  def staff_roles, do: @staff_roles

  def admin_changeset(user, attrs) do
    user
    |> cast(attrs, [:email, :role])
    |> update_change(:email, &trim_email/1)
    |> validate_required([:email, :role])
    |> validate_format(:email, ~r/^[^\s@]+@[^\s@]+$/)
    |> validate_length(:email, max: 160)
    |> unique_constraint(:email)
  end

  defp trim_email(nil), do: nil
  defp trim_email(email), do: String.trim(email)

  def confirm_changeset(user) do
    change(user, confirmed_at: NaiveDateTime.utc_now(:second))
  end
end
