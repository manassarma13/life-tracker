defmodule LifeTrackerWeb.VitalsLiveTest do
  use LifeTrackerWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  alias LifeTracker.Vitals

  @today Date.utc_today()

  setup %{conn: conn} do
    user = LifeTrackerWeb.DataCase.register_user()
    %{conn: log_in_user(conn, user), scope: LifeTrackerWeb.DataCase.scope_for(user)}
  end

  defp stat(view, label) do
    html = view |> element(~s(.lt-stat[data-label="#{label}"] .lt-stat__value)) |> render()
    [_, value] = Regex.run(~r{<strong[^>]*>(.*?)</strong>}, html)
    value
  end

  defp create_reading(scope, attrs \\ %{}) do
    {:ok, vital} =
      Vitals.create_vital(
        scope,
        Map.merge(
          %{
            metric: "weight",
            value: 72.5,
            unit: "kg",
            taken_at: DateTime.new!(@today, ~T[08:00:00], "Etc/UTC")
          },
          attrs
        )
      )

    vital
  end

  defp params(overrides \\ %{}) do
    Map.merge(
      %{
        "metric" => "weight",
        "value" => "74.2",
        "unit" => "kg",
        "notes" => "morning scale",
        "taken_at" => DateTime.new!(@today, ~T[07:30:00], "Etc/UTC") |> DateTime.to_iso8601()
      },
      overrides
    )
  end

  defp open_editor(view) do
    render_click(view |> element(".lt-row .lt-btn--primary", "Log reading"))
    assert has_element?(view, "#vital-editor")
    assert has_element?(view, "#vital-form")
    view
  end

  test "renders the page with its key elements", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/vitals")

    assert has_element?(view, "#vital-filters")
    assert has_element?(view, "#vital-items")
    assert has_element?(view, ".lt-empty-state")
    refute has_element?(view, "#vital-editor")
    refute has_element?(view, ".lt-spark")
    assert stat(view, "Today") == "—"
    assert stat(view, "14-day average") == "—"
    assert has_element?(view, "#vital-items #vital-empty")
  end

  test "lists existing readings with today and average stats", %{conn: conn, scope: scope} do
    create_reading(scope, %{value: 72.5, notes: "morning"})

    create_reading(scope, %{value: 73.0, taken_at: DateTime.new!(@today, ~T[20:00:00], "Etc/UTC")})

    {:ok, view, _html} = live(conn, ~p"/vitals")

    assert has_element?(view, "#vital-items .lt-item")
    refute has_element?(view, ".lt-empty-state")
    assert has_element?(view, ".lt-spark")
    assert stat(view, "Today") == "73.0"
    assert stat(view, "14-day average") == "72.8"
    assert has_element?(view, "#vital-items .lt-item__title", "73.0 kg")
    assert has_element?(view, "#vital-items .lt-item__sub", "Weight")
  end

  test "creates a reading through the form", %{conn: conn, scope: scope} do
    {:ok, view, _html} = live(conn, ~p"/vitals")

    view = open_editor(view)

    assert has_element?(view, "#vital_metric")
    assert has_element?(view, "#vital_value")
    assert has_element?(view, "#vital_unit")
    assert has_element?(view, "#vital_taken_at")
    assert has_element?(view, "#vital_notes")

    html = view |> form("#vital-form", vital: params()) |> render_submit()

    assert html =~ "Reading logged"
    refute has_element?(view, "#vital-editor")
    assert stat(view, "Today") == "74.2"
    assert has_element?(view, "#vital-items .lt-item__title", "74.2 kg")

    assert [reading] = Vitals.list_vitals(scope)
    assert reading.metric == "weight"
    assert reading.value == 74.2
    assert reading.unit == "kg"
    assert reading.notes == "morning scale"
    assert reading.taken_at == DateTime.new!(@today, ~T[07:30:00], "Etc/UTC")
    assert reading.user_id == scope.user.id
  end

  test "shows validation errors and saves nothing", %{conn: conn, scope: scope} do
    {:ok, view, _html} = live(conn, ~p"/vitals")

    view = open_editor(view)

    html = view |> form("#vital-form", vital: params(%{"value" => "-1"})) |> render_submit()

    assert html =~ "Could not log reading"
    assert has_element?(view, "#vital-editor")
    assert html =~ "must be greater than or equal to 0"
    assert Vitals.list_vitals(scope) == []

    html =
      view |> form("#vital-form", vital: params(%{"value" => "not-a-number"})) |> render_submit()

    assert html =~ "Could not log reading"
    assert html =~ "is invalid"
    assert Vitals.list_vitals(scope) == []
  end

  test "live validation reports errors on change", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/vitals")

    view = open_editor(view)

    _html = view |> form("#vital-form", vital: params(%{"taken_at" => ""})) |> render_change()

    assert has_element?(view, "#vital-form")
    assert has_element?(view, "#vital_taken_at.lt-input--error")
    assert has_element?(view, "#vital-form .lt-field__error")
  end

  test "cancel closes the editor", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/vitals")

    view = open_editor(view)

    render_click(view |> element("#vital-form button", "Cancel"))

    refute has_element?(view, "#vital-editor")
  end

  test "edits and saves an existing reading", %{conn: conn, scope: scope} do
    reading = create_reading(scope, %{value: 72.5, notes: "morning"})

    {:ok, view, _html} = live(conn, ~p"/vitals")

    render_click(view |> element("#vitals-#{reading.id} .lt-btn--ghost", "Edit"))

    assert has_element?(view, "#vital-editor")
    assert view |> element("#vital_value") |> render() =~ ~s(value="72.5")
    assert view |> element("#vital_notes") |> render() =~ "morning"

    html =
      view
      |> form("#vital-form",
        vital: %{
          "metric" => "weight",
          "value" => "71.9",
          "unit" => "kg",
          "notes" => "evening",
          "taken_at" => DateTime.new!(@today, ~T[08:00:00], "Etc/UTC") |> DateTime.to_iso8601()
        }
      )
      |> render_submit()

    assert html =~ "Reading updated"
    refute has_element?(view, "#vital-editor")
    assert stat(view, "Today") == "71.9"
    assert has_element?(view, "#vital-items .lt-item__title", "71.9 kg")

    updated = Vitals.get_vital!(scope, reading.id)
    assert updated.value == 71.9
    assert updated.notes == "evening"
    assert length(Vitals.list_vitals(scope)) == 1
  end

  test "a failed edit leaves the reading unchanged", %{conn: conn, scope: scope} do
    reading = create_reading(scope, %{value: 72.5})

    {:ok, view, _html} = live(conn, ~p"/vitals")

    render_click(view |> element("#vitals-#{reading.id} .lt-btn--ghost", "Edit"))

    html = view |> form("#vital-form", vital: %{"value" => "200000"}) |> render_submit()

    assert html =~ "Could not update reading"
    assert has_element?(view, "#vital-editor")
    assert Vitals.get_vital!(scope, reading.id).value == 72.5
  end

  test "deletes a reading", %{conn: conn, scope: scope} do
    reading = create_reading(scope)

    {:ok, view, _html} = live(conn, ~p"/vitals")

    assert has_element?(view, "#vital-items .lt-item__title", "72.5 kg")
    assert stat(view, "Today") == "72.5"

    html = render_click(view |> element("#vitals-#{reading.id} .lt-btn--danger"))

    assert html =~ "Reading deleted"
    refute has_element?(view, "#vital-items .lt-item__title", "72.5 kg")
    assert has_element?(view, ".lt-empty-state")
    assert stat(view, "Today") == "—"
    assert Vitals.list_vitals(scope) == []
  end

  test "filters by metric chip", %{conn: conn, scope: scope} do
    create_reading(scope, %{metric: "weight", value: 72.5, unit: "kg"})
    create_reading(scope, %{metric: "steps", value: 8000.0, unit: "steps"})
    create_reading(scope, %{metric: "sleep_hours", value: 7.5, unit: "h"})

    {:ok, view, _html} = live(conn, ~p"/vitals")

    assert has_element?(view, "#vital-items .lt-item__title", "72.5 kg")
    refute has_element?(view, "#vital-items .lt-item__title", "8000.0 steps")

    html = render_click(view |> element("#vital-filters button", "Steps"))

    assert html =~ "8000.0 steps"
    refute html =~ "72.5 kg"
    refute html =~ "7.5 h"
    assert stat(view, "Today") == "8000.0"
    assert has_element?(view, "#vital-filters .lt-chip.is-active", "Steps")

    html = render_click(view |> element("#vital-filters button", "Sleep hours"))

    assert html =~ "7.5 h"
    refute html =~ "8000.0 steps"
    assert stat(view, "Today") == "7.5"

    html = render_click(view |> element("#vital-filters button", "Weight"))

    assert html =~ "72.5 kg"
    refute html =~ "7.5 h"
    assert stat(view, "Today") == "72.5"
  end

  test "a new reading on another metric switches the view to it", %{conn: conn, scope: scope} do
    create_reading(scope, %{metric: "weight", value: 72.5})

    {:ok, view, _html} = live(conn, ~p"/vitals")

    view = open_editor(view)

    html =
      view
      |> form("#vital-form",
        vital: params(%{"metric" => "resting_hr", "value" => "58", "unit" => "bpm"})
      )
      |> render_submit()

    assert html =~ "Reading logged"
    assert has_element?(view, "#vital-items .lt-item__title", "58.0 bpm")
    refute has_element?(view, "#vital-items .lt-item__title", "72.5 kg")
    assert stat(view, "Today") == "58.0"
    assert has_element?(view, "#vital-filters .lt-chip.is-active", "Resting hr")
  end

  test "refreshes when another process changes a reading", %{conn: conn, scope: scope} do
    {:ok, view, _html} = live(conn, ~p"/vitals")

    {:ok, _} =
      Vitals.create_vital(scope, %{
        metric: "weight",
        value: 70.1,
        unit: "kg",
        taken_at: DateTime.new!(@today, ~T[06:00:00], "Etc/UTC")
      })

    _ = :sys.get_state(view.pid)

    assert has_element?(view, "#vital-items .lt-item__title", "70.1 kg")
    assert stat(view, "14-day average") == "70.1"
  end
end
