defmodule SeatyReservationWeb.Layouts do
  use SeatyReservationWeb, :html

  alias SeatyReservation.Authorization
  alias SeatyReservation.Users.User

  defp navigation_items(role) do
    [
      {"Productions", ~p"/productions", ["productions"], nil},
      {"Events", ~p"/events", ["events"], nil},
      {"Reservations", ~p"/reservations", ["reservations"], nil}
    ] ++ users_navigation(role) ++ [{"Logout", ~p"/users/log_out", nil, "delete"}]
  end

  defp users_navigation(role) do
    if Authorization.allowed?(Authorization.can(role), :index, User) do
      [{"Users", ~p"/users", ["users"], nil}]
    else
      []
    end
  end

  defp nav_current(_conn, nil), do: nil

  defp nav_current(%{path_info: ["events", _id, "reservation_groups" | _]}, section) do
    if section == ["reservations"], do: "location"
  end

  defp nav_current(%{path_info: path}, section) do
    cond do
      path == section -> "page"
      List.starts_with?(path, section) -> "location"
      true -> nil
    end
  end

  defp navigation_links(assigns) do
    ~H"""
    <li :for={{label, href, section, method} <- navigation_items(@conn.assigns.current_user.role)}>
      <.link
        href={href}
        method={method || "get"}
        class={[link_classes(:navigation), @link_class]}
        aria-current={nav_current(@conn, section)}
      >
        <%= label %>
      </.link>
    </li>
    """
  end

  embed_templates "layouts/*"
end
