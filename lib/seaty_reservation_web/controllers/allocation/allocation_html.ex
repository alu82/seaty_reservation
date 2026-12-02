defmodule SeatyReservationWeb.AllocationHTML do
  use SeatyReservationWeb, :html
  import SeatyReservationWeb.Commons

  def partial_allocation_message(%{"outcome" => "budget_reached"}) do
    "Some groups remain unseated. The search reached its budget. A complete plan may still exist. Try a larger budget if available."
  end

  def partial_allocation_message(%{"outcome" => "search_ended"}) do
    "Some groups remain unseated. The search found no complete plan under these settings. Try a different distance range."
  end

  def partial_allocation_message(_summary), do: nil

  embed_templates "allocation_html/*"
end
