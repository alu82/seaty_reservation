defmodule SeatyReservation.Users.UserNotifier do
  import Swoosh.Email

  alias SeatyReservation.Mailer

  def deliver_sign_in_code(user, code) do
    deliver(user.email, "Your SeatyReservation sign-in code", """
    Your sign-in code is: #{code}

    Enter it in the browser where you requested it. The code expires in 10 minutes.

    If you didn't request a code, you can ignore this email.
    """)
  end

  def deliver_invitation(user, sign_in_url) do
    deliver(user.email, "You’re invited to SeatyReservation", """
    Your staff account is ready. To sign in, open #{sign_in_url} and request a code using this email address.
    """)
  end

  defp deliver(recipient, subject, body) do
    new()
    |> to(recipient)
    |> from({"SeatyReservation", Application.fetch_env!(:seaty_reservation, :smtp_user)})
    |> subject(subject)
    |> text_body(body)
    |> Mailer.deliver()
  rescue
    _ -> {:error, :delivery_failed}
  end
end
