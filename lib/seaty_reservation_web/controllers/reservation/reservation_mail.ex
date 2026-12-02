defmodule SeatyReservation.ReservationEmail do
  use Phoenix.Swoosh,
    template_root: "lib/seaty_reservation_web/controllers/reservation/reservation_html",
    template_path: "mail"

  import SeatyReservationWeb.Commons

  use Gettext, backend: SeatyReservationWeb.Gettext

  def waitlist(entry, event) do
    performance = Calendar.strftime(event.datetime, "%d.%m.%Y")
    performance_time = Calendar.strftime(event.datetime, "%H:%M")
    deadline = Calendar.strftime(entry.expires_at, "%d.%m.%Y")

    body =
      [
        gettext("Dear %{name},", name: entry.name),
        ngettext(
          "You are on our waiting list for %{count} seat for the performance on %{date} at %{time}.",
          "You are on our waiting list for %{count} seats for the performance on %{date} at %{time}.",
          entry.seats,
          date: performance,
          time: performance_time
        ),
        gettext(
          "If we can allocate seats to you by %{date}, you will automatically receive a reservation confirmation.",
          date: deadline
        ),
        gettext(
          "If you no longer need the seats, please send a short message to %{contact}.",
          contact: box_office_email()
        ),
        gettext("Kind regards,\nAlexander Ludwig on behalf of Südtiroler Volksbühne München e.V.")
      ]
      |> Enum.join("\n\n")

    new()
    |> to({entry.name, entry.contact})
    |> from({"Südtiroler Volksbühne", Application.fetch_env!(:seaty_reservation, :smtp_user)})
    |> subject(gettext("Waiting list entry confirmed"))
    |> text_body(body)
  end

  def confirmation(reservation, event) do
    reservation_link =
      "#{System.get_env("SY_API_URL")}/reservations/#{reservation.id}?token=#{URI.encode_www_form(reservation.token)}"

    mail_params = %{
      :name => reservation.name,
      :seats => reservation.seats,
      :event_date => event.datetime,
      :reservation_code => reservation.code,
      :reservation_link => reservation_link
    }

    subject = System.get_env("SY_MAIL_SUBJECT") || "Reservierung erfolgreich"

    new()
    |> to({reservation.name, reservation.contact})
    |> cc(System.get_env("SY_SMTP_USER"))
    |> from(
      {"Südtiroler Volksbühne Kartenreservierung",
       Application.get_env(:seaty_reservation, :smtp_user)}
    )
    |> subject("#{subject} - Reservierungsnummer #{reservation.code}")
    |> render_body("confirmation_mail.html", mail_params)
  end

  def cancellation(reservation, event) do
    reservation_link =
      "#{System.get_env("SY_API_URL")}/reservations/#{reservation.id}?token=#{URI.encode_www_form(reservation.token)}"

    mail_params = %{
      :name => reservation.name,
      :event_date => event.datetime,
      :reservation_link => reservation_link
    }

    new()
    |> to({reservation.name, reservation.contact})
    |> cc(System.get_env("SY_SMTP_USER"))
    |> from(
      {"Südtiroler Volksbühne Kartenreservierung",
       Application.get_env(:seaty_reservation, :smtp_user)}
    )
    |> subject("Reservierung storniert - Reservierungsnummer #{reservation.code}")
    |> render_body("cancellation_mail.html", mail_params)
  end
end
