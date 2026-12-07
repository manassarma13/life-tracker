defmodule LifeTracker.Repo.Migrations.CreateProjects do
  use Ecto.Migration

  def change do
    create table(:projects) do
      add :name, :string, null: false
      add :description, :text
      add :status, :string, null: false, default: "in_progress"
      add :priority, :string, null: false, default: "medium"
      add :due_date, :date
      add :hours_logged, :float, null: false, default: 0.0

      timestamps(type: :utc_datetime)
    end

    create index(:projects, [:status])
    create index(:projects, [:due_date])
  end
end
