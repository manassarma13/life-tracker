defmodule LifeTracker.Repo.Migrations.CreateMeals do
  use Ecto.Migration

  def change do
    create table(:meals) do
      add :name, :string, null: false
      add :food, :string, null: false
      add :meal_type, :string, null: false, default: "snack"
      add :calories, :integer
      add :protein_g, :float
      add :carbs_g, :float
      add :fat_g, :float
      add :notes, :text
      add :eaten_at, :utc_datetime, null: false

      timestamps(type: :utc_datetime)
    end

    create index(:meals, [:eaten_at])
    create index(:meals, [:meal_type])
  end
end
