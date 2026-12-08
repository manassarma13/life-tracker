defmodule LifeTrackerWeb.WorkoutsLiveTest do
  use LifeTrackerWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  alias LifeTracker.Workouts

  @today Date.utc_today()

  setup %{conn: conn} do
    user = LifeTrackerWeb.DataCase.register_user()
    %{conn: log_in_user(conn, user), user: user, scope: LifeTrackerWeb.DataCase.scope_for(user)}
  end

  defp stat(view, label) do
    html = view |> element(~s(.lt-stat[data-label="#{label}"] .lt-stat__value)) |> render()
    [_, value] = Regex.run(~r{<strong[^>]*>(.*?)</strong>}, html)
    value
  end

  defp workout(scope, attrs \\ %{}) do
    {:ok, workout} =
      Workouts.create_workout(
        scope,
        Map.merge(
          %{
            name: "Push day",
            discipline: "strength",
            duration_min: 45,
            intensity: "moderate",
            calories_burned: 300,
            workout_at: DateTime.new!(@today, ~T[08:00:00], "Etc/UTC")
          },
          attrs
        )
      )

    workout
  end

  defp open_editor(view) do
    render_click(view |> element("#workout-filters ~ div .lt-btn--primary"))
    assert has_element?(view, "#workout-editor")
    assert has_element?(view, "#workout-form")
    view
  end

  defp params(overrides \\ %{}) do
    Map.merge(
      %{
        "name" => "Leg session",
        "discipline" => "strength",
        "duration_min" => "60",
        "intensity" => "high",
        "calories_burned" => "420",
        "muscle_group" => "legs",
        "notes" => "squats + lunges",
        "workout_at" => DateTime.new!(@today, ~T[10:00:00], "Etc/UTC") |> DateTime.to_iso8601()
      },
      overrides
    )
  end

  test "renders the page with its key elements", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/workouts")

    assert has_element?(view, "#workout-filters")
    assert has_element?(view, "#workout-items")
    assert has_element?(view, ".lt-empty-state")
    refute has_element?(view, "#workout-editor")
    assert stat(view, "Sessions") == "0"
    assert stat(view, "Minutes") == "0"
    assert stat(view, "This week") == "0"
    assert stat(view, "Burned") == "0"
  end

  test "lists existing workouts and totals", %{conn: conn, scope: scope} do
    workout(scope, %{name: "Push day", duration_min: 45, calories_burned: 300})

    workout(scope, %{name: "Swim", discipline: "swimming", duration_min: 30, calories_burned: 250})

    {:ok, view, _html} = live(conn, ~p"/workouts")

    assert has_element?(view, "#workout-items")
    refute has_element?(view, ".lt-empty-state")
    assert stat(view, "Sessions") == "2"
    assert stat(view, "Minutes") == "75"
    assert stat(view, "Burned") == "550"
    assert view |> element("#workout-items") |> render() =~ "Swim"
  end

  test "creates a workout through the form", %{conn: conn, scope: scope} do
    {:ok, view, _html} = live(conn, ~p"/workouts")

    view = open_editor(view)

    html =
      view
      |> form("#workout-form", workout: params())
      |> render_submit()

    assert html =~ "Workout logged"
    assert stat(view, "Sessions") == "1"
    assert stat(view, "Minutes") == "60"
    assert stat(view, "Burned") == "420"
    assert view |> element("#workout-items") |> render() =~ "Leg session"
    refute has_element?(view, "#workout-editor")

    assert [workout_row] = Workouts.list_workouts(scope)
    assert workout_row.name == "Leg session"
    assert workout_row.discipline == "strength"
    assert workout_row.duration_min == 60
    assert workout_row.intensity == "high"
    assert workout_row.calories_burned == 420
    assert workout_row.user_id == scope.user.id
  end

  test "shows validation errors and keeps the editor open", %{conn: conn, scope: scope} do
    {:ok, view, _html} = live(conn, ~p"/workouts")

    view = open_editor(view)

    html =
      view
      |> form("#workout-form", workout: params(%{"duration_min" => "0"}))
      |> render_submit()

    assert html =~ "Could not log workout"
    assert has_element?(view, "#workout-editor")
    assert html =~ "must be greater than 0"
    assert stat(view, "Sessions") == "0"
    assert Workouts.list_workouts(scope) == []

    html =
      view
      |> form("#workout-form", workout: params(%{"name" => ""}))
      |> render_submit()

    assert html =~ "Could not log workout"
    assert has_element?(view, "#workout-editor")
    assert has_element?(view, "#workout-form .lt-field__error", "can't be blank")
    assert Workouts.list_workouts(scope) == []
  end

  test "live validation updates the form on change", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/workouts")

    view = open_editor(view)

    _html =
      view
      |> form("#workout-form", workout: params(%{"name" => ""}))
      |> render_change()

    assert has_element?(view, "#workout-form")
    assert has_element?(view, "#workout-form .lt-field__error", "can't be blank")
  end

  test "cancel closes the editor", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/workouts")

    view = open_editor(view)

    render_click(view |> element("#workout-form button", "Cancel"))

    refute has_element?(view, "#workout-editor")
  end

  test "edits and saves an existing workout", %{conn: conn, scope: scope} do
    workout = workout(scope, %{name: "Push day", duration_min: 45})

    {:ok, view, _html} = live(conn, ~p"/workouts")

    render_click(view |> element("#workouts-#{workout.id} .lt-btn--ghost", "Edit"))

    assert has_element?(view, "#workout-editor")
    assert view |> element("#workout-form #workout_name") |> render() =~ "Push day"

    html =
      view
      |> form("#workout-form",
        workout: %{
          "name" => "Push day A",
          "discipline" => "strength",
          "duration_min" => "55",
          "intensity" => "low",
          "calories_burned" => "280",
          "workout_at" => DateTime.new!(@today, ~T[08:00:00], "Etc/UTC") |> DateTime.to_iso8601()
        }
      )
      |> render_submit()

    assert html =~ "Workout updated"
    assert stat(view, "Minutes") == "55"
    refute has_element?(view, "#workout-editor")

    updated = Workouts.get_workout!(scope, workout.id)
    assert updated.name == "Push day A"
    assert updated.duration_min == 55
    assert updated.intensity == "low"
    assert updated.calories_burned == 280
  end

  test "failed edit keeps the row unchanged", %{conn: conn, scope: scope} do
    workout = workout(scope, %{name: "Push day", duration_min: 45})

    {:ok, view, _html} = live(conn, ~p"/workouts")

    render_click(view |> element("#workouts-#{workout.id} .lt-btn--ghost", "Edit"))

    html =
      view
      |> form("#workout-form", workout: %{"duration_min" => "900"})
      |> render_submit()

    assert html =~ "Could not update workout"
    assert has_element?(view, "#workout-editor")
    assert Workouts.get_workout!(scope, workout.id).duration_min == 45
  end

  test "deletes a workout", %{conn: conn, scope: scope} do
    workout = workout(scope)

    {:ok, view, _html} = live(conn, ~p"/workouts")

    assert stat(view, "Sessions") == "1"

    html = render_click(view |> element("#workouts-#{workout.id} .lt-btn--danger"))

    assert html =~ "Workout deleted"
    assert stat(view, "Sessions") == "0"
    assert has_element?(view, ".lt-empty-state")
    assert Workouts.list_workouts(scope) == []
  end

  test "filters by discipline", %{conn: conn, scope: scope} do
    workout(scope, %{name: "Push day", discipline: "strength"})
    workout(scope, %{name: "Swim", discipline: "swimming"})

    {:ok, view, _html} = live(conn, ~p"/workouts")

    _html = render_click(view |> element("#workout-filters button", "Strength"))

    assert has_element?(view, "#workout-items .lt-item__title", "Push day")
    refute has_element?(view, "#workout-items .lt-item__title", "Swim")
    assert stat(view, "Sessions") == "1"
    assert stat(view, "Minutes") == "45"

    _html = render_click(view |> element("#workout-filters button", "Swimming"))

    assert has_element?(view, "#workout-items .lt-item__title", "Swim")
    refute has_element?(view, "#workout-items .lt-item__title", "Push day")
    assert stat(view, "Sessions") == "1"

    _html = render_click(view |> element("#workout-filters button", "All types"))

    assert has_element?(view, "#workout-items .lt-item__title", "Push day")
    assert has_element?(view, "#workout-items .lt-item__title", "Swim")
    assert stat(view, "Sessions") == "2"
  end

  test "filters by day", %{conn: conn, scope: scope} do
    yesterday = Date.add(@today, -1)

    workout(scope, %{
      name: "Today session",
      workout_at: DateTime.new!(@today, ~T[09:00:00], "Etc/UTC")
    })

    workout(scope, %{
      name: "Old session",
      workout_at: DateTime.new!(yesterday, ~T[09:00:00], "Etc/UTC")
    })

    {:ok, view, _html} = live(conn, ~p"/workouts")

    assert stat(view, "Sessions") == "2"

    _html = render_click(view |> element("#workout-filters button", "Today"))

    assert has_element?(view, "#workout-items .lt-item__title", "Today session")
    refute has_element?(view, "#workout-items .lt-item__title", "Old session")
    assert stat(view, "Sessions") == "1"
    assert has_element?(view, "#workout-items")

    _html = render_click(view |> element("#workout-filters button", "All days"))

    assert has_element?(view, "#workout-items .lt-item__title", "Today session")
    assert has_element?(view, "#workout-items .lt-item__title", "Old session")
    assert stat(view, "Sessions") == "2"
  end

  test "refreshes when another process changes a workout", %{conn: conn, scope: scope} do
    {:ok, view, _html} = live(conn, ~p"/workouts")

    {:ok, _} =
      Workouts.create_workout(scope, %{
        name: "External session",
        discipline: "yoga",
        duration_min: 20,
        intensity: "low",
        workout_at: DateTime.new!(@today, ~T[07:00:00], "Etc/UTC")
      })

    _ = :sys.get_state(view.pid)

    assert stat(view, "Sessions") == "1"
    assert view |> element("#workout-items") |> render() =~ "External session"
  end
end
