defmodule LifeTracker.Repo.Migrations.CreateWorkouts do
  use Ecto.Migration

  def change do
    create table(:workouts) do
      add :name, :string, null: false
      add :discipline, :string, null: false, default: "strength"
      add :duration_min, :integer, null: false
      add :intensity, :string, null: false, default: "moderate"
      add :calories_burned, :integer
      add :muscle_group, :string
      add :notes, :text
      add :workout_at, :utc_datetime, null: false

      timestamps(type: :utc_datetime)
    end

    create index(:workouts, [:workout_at])
    create index(:workouts, [:discipline])
  end
end
