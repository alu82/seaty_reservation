defmodule SeatyReservationWeb.CoreComponentsTest do
  use ExUnit.Case, async: true

  import Phoenix.LiveViewTest
  alias SeatyReservationWeb.CoreComponents

  test "a shared select displays its validation error next to the labelled control" do
    html =
      render_component(&CoreComponents.input/1,
        type: "select",
        id: "performance",
        name: "performance",
        label: "Performance",
        options: [{"Matinee", "matinee"}],
        value: "matinee",
        errors: ["Choose another performance"]
      )
      |> Floki.parse_document!()

    assert Floki.find(html, ~s(label[for="performance"])) |> Floki.text() |> String.trim() ==
             "Performance"
    assert [_] = Floki.find(html, "select#performance.border-danger option[selected]")
    assert Floki.find(html, "select#performance + p.text-danger") |> Floki.text() =~
             "Choose another performance"
  end
end
