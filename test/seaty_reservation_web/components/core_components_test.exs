defmodule SeatyReservationWeb.CoreComponentsTest do
  use ExUnit.Case, async: true

  use Phoenix.Component
  import Phoenix.LiveViewTest
  alias Phoenix.LiveView.LiveStream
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
        errors: ["Choose another performance"],
        "aria-describedby": "performance-help"
      )
      |> Floki.parse_document!()

    assert Floki.find(html, ~s(label[for="performance"])) |> Floki.text() |> String.trim() ==
             "Performance"
    assert [_] = Floki.find(html, "select#performance.border-danger option[selected]")
    assert Floki.attribute(html, "#performance", "aria-describedby") ==
             ["performance-help performance-errors"]
    assert Floki.attribute(html, "#performance", "aria-invalid") == ["true"]
    assert Floki.find(html, "select#performance + #performance-errors p.text-danger") |> Floki.text() =~
             "Choose another performance"
  end

  test "flash messages have unique IDs and a dedicated dismiss button" do
    document =
      render_component(&CoreComponents.flash_group/1,
        flash: %{"info" => "Saved", "error" => "Check the form"}
      )
      |> Floki.parse_document!()

    assert [info] = Floki.find(document, "#flash-info")
    assert [error] = Floki.find(document, "#flash-error")
    for flash <- [info, error] do
      assert Floki.attribute(flash, "phx-click") == []
      assert [_] = Floki.find(flash, "button[phx-click][aria-label]")
    end
  end

  test "streamed tables keep row IDs and stream each summary and its details together" do
    for expandable <- [false, true] do
      rows =
        :entries
        |> LiveStream.new("0", [%{id: 42, name: "Example"}], [])
        |> LiveStream.mark_consumable()

      document =
        render_component(&table_fixture/1, rows: rows, expandable: expandable)
        |> Floki.parse_document!()

      if expandable do
        assert [_] = Floki.find(document, "table#entries[phx-update=stream] > thead#entries-head")
        assert [_] = Floki.find(document, "table#entries[phx-update=stream] > tbody#entries-42 > tr#entries-42-summary")
        assert [_] = Floki.find(document, "tbody#entries-42 > tr#entries-42-summary + tr#entries-42-details")
      else
        assert [_] = Floki.find(document, "tbody#entries[phx-update=stream] > tr#entries-42")
      end
    end
  end

  defp table_fixture(assigns) do
    ~H"""
    <CoreComponents.table id="entries" rows={@rows} row_item={&elem(&1, 1)} expand_label={& &1.name}>
      <:col :let={entry} label="Name"><%= entry.name %></:col>
      <:details :if={@expandable} :let={entry}><%= entry.name %></:details>
    </CoreComponents.table>
    """
  end
end
