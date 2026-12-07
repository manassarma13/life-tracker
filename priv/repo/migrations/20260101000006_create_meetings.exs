defmodule LifeTracker.Repo.Migrations.CreateMeetings do
  use Ecto.Migration

  def change do
    create table(:meetings) do
      add :title, :string, null: false
      add :agenda, :text
      add :outcome, :text
      add :attendees, {:array, :string}, null: false, default: []
      add :location, :string
      add :duration_min, :integer, null: false, default: 30
      add :status, :string, null: false, default: "scheduled"
      add :meeting_at, :utc_datetime, null: false

      timestamps(type: :utc_datetime)
    end

    create index(:meetings, [:meeting_at])
    create index(:meetings, [:status])
  end
end
