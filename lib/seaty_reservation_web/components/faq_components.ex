defmodule SeatyReservationWeb.FaqComponents do
  @moduledoc """
  Provides FAQ components for the reservation system.
  """
  use Phoenix.Component

  import SeatyReservationWeb.CoreComponents
  import SeatyReservationWeb.Commons, only: [box_office_email: 0]
  use Gettext, backend: SeatyReservationWeb.Gettext

  @doc """
  Renders the reservation FAQ section with all common questions and answers.
  """
  def reservation_faq(assigns) do
    ~H"""
    <.faq>
      <:item question={gettext("Wie und wann bezahle ich meine Reservierung?")}>
        <%= gettext(
          "Die Bezahlung erfolgt bequem an der Abendkasse bei der Kartenabholung. Sie können sowohl bar als auch mit Karte bezahlen."
        ) %>
      </:item>
      <:item question={gettext("Erhalte ich eine Bestätigung?")}>
        <%= gettext(
          "Ja, Sie erhalten eine Bestätigung mit Reservierungsnummer an Ihre E-Mail-Adresse. Sollten Sie diese nicht erhalten haben, wenden Sie sich bitte an %{contact}. Ihre Reservierungsdetails können Sie jederzeit über den Bestätigungslink einsehen.",
          contact: System.get_env("SY_SMTP_USER")
        ) %>
      </:item>
      <:item question={gettext("Wann ist Einlass?")}>
        <%= gettext("Der Einlass beginnt 90 Minuten vor Vorstellungsbeginn.") %>
      </:item>
      <:item question={gettext("Wann muss ich die Karten abholen?")}>
        <%= gettext(
          "Bitte holen Sie Ihre reservierten Karten spätestens 30 Minuten vor Vorstellungsbeginn mit Ihrer Reservierungsnummer ab. Andernfalls verfällt die Reservierung und die Karten werden an der Abendkasse vergeben."
        ) %>
      </:item>
      <:item question={gettext("Wie werden die Plätze zugeteilt?")}>
        <%= gettext(
          "Die Einteilung der Plätze (Tisch- und Sitznummer) erfolgt ein oder zwei Tage vor der Aufführung. Dabei gilt das Prinzip „Wer zuerst kommt, mahlt zuerst“ – das bedeutet, je früher Sie Ihre Reservierung vornehmen, desto bessere Plätze können wir Ihnen zuweisen. Wir bemühen uns, allen Gästen einen angenehmen Theaterbesuch zu ermöglichen und versuchen, auch auf besondere Bedürfnisse Rücksicht zu nehmen."
        ) %>
      </:item>
      <:item question={gettext("Was passiert wenn jemand nicht kommen kann?")}>
        <%= gettext(
          "Bitte teilen Sie Ausfälle so früh wie möglich mit - nicht erst an der Abendkasse. So können wir die Karten rechtzeitig für den Verkauf freigeben."
        ) %>
      </:item>
      <:item question={gettext("Kann ich später noch zusätzliche Karten bestellen?")}>
        <%= gettext(
          "Wenn genügend Plätze direkt buchbar sind, können Sie zusätzliche Karten separat buchen. Sind es zu wenige, können Sie sich bei geöffneter Warteliste für die zusätzlichen Karten eintragen. Geben Sie in beiden Fällen Ihre bestehende Reservierungsnummer im Kommentarfeld an. Wir bemühen uns um angrenzende Plätze."
        ) %>
      </:item>
      <:item question={gettext("Kann ich meine Reservierung stornieren?")}>
        <%= gettext(
          "Ja, eine Stornierung ist möglich. Bitte antworten Sie dazu auf Ihre Bestätigungs-E-Mail."
        ) %>
      </:item>
      <:item question={gettext("Was wenn ich mehr Karten benötige als noch verfügbar sind?")}>
        <%= gettext(
          "Wenn für Ihre Gruppe nicht genügend Plätze direkt buchbar sind, können Sie sich bei geöffneter Warteliste über das Formular für die gewünschte Anzahl eintragen."
        ) %>
      </:item>
      <:item question={gettext("Wie lange gilt mein Wartelisteneintrag und wie kann ich ihn zurückziehen?")}>
        <p>
          <%= gettext(
            "Ihr Eintrag gilt bis zu der Frist, die Sie im Formular gewählt haben. Wenn Sie die Karten nicht mehr benötigen, schreiben Sie bitte an %{contact}.",
            contact: box_office_email()
          ) %>
        </p>
        <p class="mt-2">
          <%= gettext(
            "Angenommen, ich möchte zur Vorstellung am 22.11.2027 um 16:00 Uhr und wähle „Bis 2 Tage vor der Aufführung“. Dann kann das Team bis zum 20.11.2027 um 16:00 Uhr Karten für mich reservieren. Wenn ich vorher merke, dass ich doch nicht kommen kann, schreibe ich dem Team eine E-Mail."
          ) %>
        </p>
      </:item>
      <:item question={gettext("What are the seats in the balcony like?")}>
        <%= gettext(
          "The balcony has tables and is separate from the main seating area. The view of the stage is good, similar to the view from the back of the main hall."
        ) %>
      </:item>
    </.faq>
    """
  end
end
