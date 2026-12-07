defmodule LifeTrackerWeb.Api.WorkoutController do
  use LifeTrackerWeb, :controller

  alias LifeTracker.Workouts

  def index(conn, params) do
    date = date_param(params["date"])

    opts =
      [limit: parse_int(params["limit"], 100)] ++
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

  defp date_param(nil) do
    Date.utc_today()
  end

  defp date_param(value) do
    case Date.from_iso8601(value) do
      {:ok, date} -> date
      _ -> Date.utc_today()
    end
  end

  defp parse_int(nil, default), do: default

  defp parse_int(value, default) do
    case Integer.parse(value) do
      {int, _} -> int
      :error -> default
    end
  end

  defp maybe(_key, nil), do: []
  defp maybe(key, value), do: [{key, value}]

  defp errors_json(changeset) do
    Ecto.Changeset.traverse_errors(changeset, fn {msg, opts} ->
      Enum.reduce(opts, msg, fn {key, value}, acc ->
        String.replace(acc, "%{#{key}}", to_string(value))
      end)
    end)
  end
end
