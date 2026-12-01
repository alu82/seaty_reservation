defmodule SeatyReservationWeb.Layouts do
  use SeatyReservationWeb, :html

  defp nav_current(%{path_info: path}, section) do
    cond do
      path == section -> "page"
      List.starts_with?(path, section) -> "location"
      true -> nil
    end
  end

  embed_templates "layouts/*"
end
