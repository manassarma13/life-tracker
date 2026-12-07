defmodule LifeTracker.Dashboard do
  alias LifeTracker.{Chores, DietGoals, Gaming, Meetings, Music, Office, Scope, Vitals, Workouts}
  alias LifeTracker.Meals

  def daily_overview(%Scope{} = scope, date \\ Date.utc_today()) do
    macros = Meals.macronutrients(scope, date)
    workout_stats = Workouts.day_stats(scope, date)
    meeting_stats = Meetings.day_stats(scope, date)
    gaming_stats = Gaming.day_stats(scope, date)

    %{
      date: date,
      meal_count: Meals.count_for_day(scope, date),
      calories: macros.calories,
      protein_g: macros.protein_g,
      carbs_g: macros.carbs_g,
      fat_g: macros.fat_g,
      workout_count: workout_stats.count,
      workout_minutes: workout_stats.minutes,
      weekly_workout_minutes: Workouts.weekly_minutes(scope, date),
      meeting_count: meeting_stats.count,
      meeting_minutes: meeting_stats.minutes,
      open_projects: Office.open_count(scope),
      project_count: Office.count_projects(scope),
      chores_pending: Chores.pending_count(scope),
      chores_overdue: Chores.overdue_count(scope),
      chore_minutes: Chores.pending_minutes(scope),
      music_minutes: Music.weekly_minutes(scope, date),
      gaming_minutes: gaming_stats.minutes,
      gaming_wins: gaming_stats.wins,
      goals:
        DietGoals.list_goals(scope, active: true)
        |> Enum.map(&DietGoals.progress(scope, &1, date)),
      vitals: %{
        weight: Vitals.latest_reading(scope, "weight", date),
        resting_hr: Vitals.latest_reading(scope, "resting_hr", date),
        sleep_hours: Vitals.latest_reading(scope, "sleep_hours", date),
        steps: Vitals.latest_reading(scope, "steps", date)
      }
    }
  end
end
