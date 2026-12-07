defmodule LifeTrackerWeb.Api.DashboardController do
  use LifeTrackerWeb, :controller

  alias LifeTracker.Dashboard

  def show(conn, params) do
    overview = Dashboard.daily_overview(conn.assigns.current_scope, date_param(params["date"]))

    json(
      conn,
      Map.take(overview, [
        :date,
        :meal_count,
        :calories,
        :protein_g,
        :carbs_g,
        :fat_g,
        :workout_count,
        :workout_minutes,
        :weekly_workout_minutes,
        :meeting_count,
        :meeting_minutes,
        :open_projects,
        :project_count,
        :chores_pending,
        :chores_overdue,
        :chore_minutes,
        :music_minutes,
        :gaming_minutes,
        :gaming_wins
      ])
    )
  end

  defp date_param(nil), do: Date.utc_today()

  defp date_param(value) do
    case Date.from_iso8601(value) do
      {:ok, date} -> date
      _ -> Date.utc_today()
    end
  end
end
