defmodule LifeTrackerWeb.DashboardLiveTest do
  use LifeTrackerWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  alias LifeTracker.{DietGoals, Meals, Workouts}

  @today Date.utc_today()

  setup :register_and_log_in_user

  defp stat(view, label) do
    html = view |> element(~s(.lt-stat[data-label="#{label}"] .lt-stat__value)) |> render()
    [_, value] = Regex.run(~r{<strong[^>]*>(.*?)</strong>}, html)
    value
  end

  test "renders the day controls and empty stats", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/")

    assert has_element?(view, "#dashboard-days")
    assert stat(view, "Calories") == "0"
    assert has_element?(view, ".lt-empty-state")
  end

  test "shows today's totals and goal progress", %{conn: conn, scope: scope} do
    {:ok, _} =
      Meals.create_meal(scope, %{
        name: "Oats bowl",
        food: "oats, banana",
        meal_type: "breakfast",
        calories: 420,
        protein_g: 18.0,
        carbs_g: 60.0,
        fat_g: 9.0,
        eaten_at: DateTime.new!(@today, ~T[08:00:00], "Etc/UTC")
      })

    {:ok, _} =
      Workouts.create_workout(scope, %{
        name: "Push day",
        discipline: "strength",
        duration_min: 45,
        intensity: "moderate",
        workout_at: DateTime.new!(@today, ~T[18:00:00], "Etc/UTC")
      })

    {:ok, _} =
      DietGoals.create_goal(scope, %{
        name: "Calorie cap",
        metric: "calories",
        target: 2_200.0,
        unit: "kcal",
        period: "daily",
        start_date: @today,
        end_date: Date.add(@today, 30),
        active: true
      })

    {:ok, view, _html} = live(conn, ~p"/")

    assert stat(view, "Calories") == "420"
    assert stat(view, "Meals") == "1"
    assert stat(view, "Workouts") == "1"
    assert has_element?(view, ".lt-meter")
    refute has_element?(view, ".lt-empty-state")
  end

  test "refreshes when another process logs data", %{conn: conn, scope: scope} do
    {:ok, view, _html} = live(conn, ~p"/")

    {:ok, _} =
      Meals.create_meal(scope, %{
        name: "Late snack",
        food: "yogurt",
        meal_type: "snack",
        calories: 250,
        eaten_at: DateTime.new!(@today, ~T[21:00:00], "Etc/UTC")
      })

    _ = :sys.get_state(view.pid)
    assert stat(view, "Calories") == "250"
  end

  test "switching the day recomputes the overview", %{conn: conn, scope: scope} do
    yesterday = Date.add(@today, -1)

    {:ok, _} =
      Meals.create_meal(scope, %{
        name: "Yesterday dinner",
        food: "rice",
        meal_type: "dinner",
        calories: 700,
        eaten_at: DateTime.new!(yesterday, ~T[20:00:00], "Etc/UTC")
      })

    {:ok, view, _html} = live(conn, ~p"/")

    assert stat(view, "Calories") == "0"

    render_click(view |> element("#dashboard-days button", "Yesterday"))

    assert stat(view, "Calories") == "700"
  end
end
