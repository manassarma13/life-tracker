defmodule LifeTracker.Repo.Migrations.AddUserOwnership do
  use Ecto.Migration

  @tables [
    {:meals, :eaten_at},
    {:diet_goals, :metric},
    {:workouts, :workout_at},
    {:vitals, :taken_at},
    {:projects, :status},
    {:meetings, :meeting_at},
    {:chores, :due_at},
    {:tracks, :listened_at},
    {:game_sessions, :session_at}
  ]

  def change do
    for {table, column} <- @tables do
      alter table(table) do
        add :user_id, references(:users, on_delete: :delete_all), null: false
      end

      create index(table, [:user_id, column])
      create index(table, [:user_id, :inserted_at])
    end

    # goal names were previously global; per-user they must stay unique
    create unique_index(:diet_goals, [:user_id, :name])
  end
end
