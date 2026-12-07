defmodule LifeTracker.Repo.Migrations.CreateChores do
  use Ecto.Migration

  def change do
    create table(:chores) do
      add :title, :string, null: false
      add :area, :string, null: false, default: "General"
      add :frequency, :string, null: false, default: "weekly"
      add :duration_min, :integer, null: false, default: 15
      add :recurring, :boolean, null: false, default: true
      add :status, :string, null: false, default: "pending"
      add :last_done_at, :utc_datetime
      add :due_at, :utc_datetime

      timestamps(type: :utc_datetime)
    end

    create index(:chores, [:due_at])
    create index(:chores, [:status])
  end
end
