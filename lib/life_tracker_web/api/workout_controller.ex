defmodule LifeTrackerWeb.Api.WorkoutController do
  use LifeTrackerWeb, :controller

  alias LifeTracker.Workouts
  import LifeTrackerWeb.Api.Params

  def index(conn, params) do
    date = date_param(params["date"])

    opts =
      [limit: clamp_limit(params["limit"])] ++
        maybe(:date, date) ++ maybe(:discipline, params["discipline"])

    workouts = Workouts.list_workouts(conn.assigns.current_scope, opts)

    json(conn, %{
      items: Enum.map(workouts, &workout_json/1),
      day: Workouts.day_stats(conn.assigns.current_scope, date),
      week: Workouts.weekly_minutes(conn.assigns.current_scope, date)
    })
  end

  def create(conn, params) do
    case Workouts.create_workout(conn.assigns.current_scope, params) do
      {:ok, workout} ->
        conn |> put_status(:created) |> json(%{item: workout_json(workout)})

      {:error, changeset} ->
        conn |> put_status(:unprocessable_entity) |> json(%{errors: errors_json(changeset)})
    end
  end

  defp workout_json(workout) do
    %{
      id: workout.id,
      name: workout.name,
      discipline: workout.discipline,
      duration_min: workout.duration_min,
      intensity: workout.intensity,
      calories_burned: workout.calories_burned,
      muscle_group: workout.muscle_group,
      workout_at: workout.workout_at
    }
  end
end
