defmodule LifeTrackerWeb.DietGoalsLiveTest do
  use LifeTrackerWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  alias LifeTracker.DietGoals
  alias LifeTracker.Meals

  @today Date.utc_today()

  setup %{conn: conn} do
    user = LifeTrackerWeb.DataCase.register_user()
    %{conn: log_in_user(conn, user), scope: LifeTrackerWeb.DataCase.scope_for(user)}
  end

  defp goal_params(name, overrides \\ %{}) do
    Map.merge(
      %{
        "name" => name,
        "metric" => "calories",
        "target" => "2200",
        "unit" => "kcal",
        "period" => "daily",
        "start_date" => Date.to_string(@today),
        "end_date" => Date.to_string(Date.add(@today, 30)),
        "active" => "true"
      },
      overrides
    )
  end

  defp create_goal(scope, attrs) do
    {:ok, goal} = DietGoals.create_goal(scope, attrs)
    goal
  end

  defp stat(view, label) do
    html = view |> element(~s(.lt-stat[data-label="#{label}"] .lt-stat__value)) |> render()
    [_, value] = Regex.run(~r{<strong[^>]*>(.*?)</strong>}, html)
    value
  end

  test "renders the goal page with its key elements", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/diet/goals")

    assert has_element?(view, "#goal-filters")
    assert has_element?(view, "#goal-items")
    assert has_element?(view, ".lt-empty-state")
    assert has_element?(view, ".lt-row .lt-btn--primary")
    refute has_element?(view, "#goal-editor")
    assert stat(view, "Goals") == "0"
  end

  test "creates a goal through the form", %{conn: conn, scope: scope} do
    {:ok, view, _html} = live(conn, ~p"/diet/goals")

    view |> element(".lt-row .lt-btn--primary", "New goal") |> render_click()

    assert has_element?(view, "#goal-editor")
    assert has_element?(view, "#goal-form")
    assert has_element?(view, "#goal_name")
    assert has_element?(view, "#goal_metric")
    assert has_element?(view, "#goal_target")
    assert has_element?(view, "#goal_active")

    html = view |> element("#goal-form") |> render_submit(%{"goal" => goal_params("Calorie cap")})

    assert html =~ "Goal saved"
    refute has_element?(view, "#goal-editor")

    goal = DietGoals.list_goals(scope) |> Enum.find(&(&1.name == "Calorie cap"))
    assert goal
    assert goal.target == 2200.0
    assert goal.active == true

    assert has_element?(view, "#goal-items .lt-item__title", "Calorie cap")
    assert stat(view, "Goals") == "1"
  end

  test "shows a validation error and saves nothing", %{conn: conn, scope: scope} do
    {:ok, view, _html} = live(conn, ~p"/diet/goals")

    view |> element(".lt-row .lt-btn--primary", "New goal") |> render_click()

    html =
      view
      |> element("#goal-form")
      |> render_submit(goal_params("Broken goal", %{"target" => "0"}))

    assert html =~ "Could not save goal"
    assert has_element?(view, "#goal-form .lt-field__error")
    assert DietGoals.list_goals(scope) == []
  end

  test "edits and saves an existing goal", %{conn: conn, scope: scope} do
    goal =
      create_goal(scope, %{
        name: "Protein floor",
        metric: "protein",
        target: 120.0,
        unit: "g",
        period: "daily",
        start_date: @today,
        end_date: Date.add(@today, 30),
        active: true
      })

    {:ok, view, _html} = live(conn, ~p"/diet/goals")

    view |> element("#goal-items .lt-item button", "Edit") |> render_click()

    assert has_element?(view, "#goal-editor")
    assert has_element?(view, ~s(#goal_name[value="Protein floor"]))

    html =
      view
      |> element("#goal-form")
      |> render_submit(%{"goal" => %{"target" => "150"}})

    assert html =~ "Goal updated"

    updated = DietGoals.get_goal!(scope, goal.id)
    assert updated.target == 150.0
    assert updated.name == "Protein floor"
  end

  test "deletes a goal", %{conn: conn, scope: scope} do
    create_goal(scope, %{
      name: "Carb limit",
      metric: "carbs",
      target: 260.0,
      unit: "g",
      period: "weekly",
      start_date: @today,
      end_date: Date.add(@today, 30),
      active: true
    })

    {:ok, view, _html} = live(conn, ~p"/diet/goals")

    assert has_element?(view, "#goal-items .lt-item__title", "Carb limit")

    html = view |> element("#goal-items .lt-btn--danger") |> render_click()

    assert html =~ "Goal deleted"
    refute has_element?(view, "#goal-items .lt-item__title", "Carb limit")
    assert has_element?(view, ".lt-empty-state")
    assert DietGoals.list_goals(scope) == []
  end

  test "the active checkbox round-trips and drives the filter", %{conn: conn, scope: scope} do
    goal =
      create_goal(scope, %{
        name: "Fat cap",
        metric: "fat",
        target: 70.0,
        unit: "g",
        period: "daily",
        start_date: @today,
        end_date: Date.add(@today, 30),
        active: true
      })

    {:ok, view, _html} = live(conn, ~p"/diet/goals")

    view |> element("#goal-items .lt-item button", "Edit") |> render_click()

    assert has_element?(view, "#goal_active[checked]")

    view |> element("#goal-form") |> render_change(%{"goal" => %{"active" => "false"}})

    refute has_element?(view, "#goal_active[checked]")

    html = view |> element("#goal-form") |> render_submit(%{"goal" => %{"active" => "false"}})
    assert html =~ "Goal updated"

    assert DietGoals.get_goal!(scope, goal.id).active == false

    view |> element("#goal-filters button", "All") |> render_click()
    assert has_element?(view, "#goal-items .lt-item__title", "Fat cap")

    view |> element("#goal-filters button", "Active") |> render_click()
    refute has_element?(view, "#goal-items .lt-item__title", "Fat cap")
    assert has_element?(view, ".lt-empty-state")
  end

  test "goal progress reflects logged meals", %{conn: conn, scope: scope} do
    create_goal(scope, %{
      name: "Calorie cap",
      metric: "calories",
      target: 500.0,
      unit: "kcal",
      period: "daily",
      start_date: @today,
      end_date: Date.add(@today, 30),
      active: true
    })

    {:ok, view, _html} = live(conn, ~p"/diet/goals")

    assert stat(view, "On target") == "0"
    assert has_element?(view, "#goal-items .lt-progress")

    {:ok, _} =
      Meals.create_meal(scope, %{
        name: "Oats bowl",
        food: "oats",
        meal_type: "breakfast",
        calories: 520,
        eaten_at: DateTime.new!(@today, ~T[08:00:00], "Etc/UTC")
      })

    _ = :sys.get_state(view.pid)

    assert stat(view, "On target") == "1"
    assert stat(view, "Needs attention") == "0"
  end
end
