defmodule SeatyReservationWeb.Commons do
  use Gettext, backend: SeatyReservationWeb.Gettext

  def box_office_email, do: "kartenreservierung@suedtiroler-volksbuehne.de"

  def format_events(events, availability_label \\ gettext("Plätze verfügbar")) do
    Enum.map(
      events,
      fn {dt, seats, _active, id} ->
        display_text = ~s{#{format_datetime(dt)} (#{seats} #{availability_label})}
        {display_text, id}
      end
    )
  end

  def format_datetime(dt) do
    Calendar.strftime(dt, "%d.%m.%Y %H:%M")
  end
end
