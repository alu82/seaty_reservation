defmodule SeatyReservationWeb.ReservationHTML do
  use SeatyReservationWeb, :html
  import SeatyReservationWeb.Commons

  alias SeatyReservation.Authorization
  alias SeatyReservation.Reservations.ReservationGroup

  defp can_create_group?(user), do: Authorization.can(user.role) |> Authorization.create?(ReservationGroup)

  defp event_filter_class(active) do
    [
      "rounded-md border px-3 py-1.5 text-sm font-semibold",
      if(active,
        do: "border-zinc-900 bg-zinc-900 text-white",
        else: "border-zinc-200 text-zinc-700 hover:bg-zinc-100"
      )
    ]
  end

  embed_templates "reservation_html/*"

  @doc """
  Renders a simple reservation form.
  """
  attr :changeset, Ecto.Changeset, required: true
  attr :events, :list, default: []
  attr :action, :string, required: true

  def reservation_form(assigns)

  @doc """
  Renders a full reservation form.
  """
  attr :changeset, Ecto.Changeset, required: true
  attr :events, :list, default: []
  attr :action, :string, required: true

  def reservation_form_full(assigns)
end
