defmodule LifeTracker.Repo.Migrations.CreateVitals do
  use Ecto.Migration

  def change do
    create table(:vitals) do
      add :metric, :string, null: false
      add :value, :float, null: false
      add :unit, :string, null: false, default: ""
      add :notes, :text
      add :taken_at, :utc_datetime, null: false

      timestamps(type: :utc_datetime)
    end

    create index(:vitals, [:metric, :taken_at])
  end
end
