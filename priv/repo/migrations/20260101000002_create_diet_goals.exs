defmodule LifeTracker.Repo.Migrations.CreateDietGoals do
  use Ecto.Migration

  def change do
    create table(:diet_goals) do
      add :name, :string, null: false
      add :metric, :string, null: false, default: "calories"
      add :target, :float, null: false
      add :unit, :string, null: false, default: "kcal"
      add :period, :string, null: false, default: "daily"
      add :start_date, :date, null: false
      add :end_date, :date
      add :active, :boolean, null: false, default: true

      timestamps(type: :utc_datetime)
    end

    create index(:diet_goals, [:metric])
    create unique_index(:diet_goals, [:name])
  end
end
