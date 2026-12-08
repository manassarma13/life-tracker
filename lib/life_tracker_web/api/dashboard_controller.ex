defmodule LifeTrackerWeb.Api.DashboardController do
  use LifeTrackerWeb, :controller

  alias LifeTracker.Dashboard
  import LifeTrackerWeb.Api.Params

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
end
