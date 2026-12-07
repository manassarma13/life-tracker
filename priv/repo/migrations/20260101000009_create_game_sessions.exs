defmodule LifeTracker.Repo.Migrations.CreateGameSessions do
  use Ecto.Migration

  def change do
    create table(:game_sessions) do
      add :game, :string, null: false
      add :platform, :string, null: false, default: "pc"
      add :duration_min, :integer, null: false
      add :outcome, :string, null: false, default: "none"
      add :score, :integer
      add :notes, :text
      add :session_at, :utc_datetime, null: false

      timestamps(type: :utc_datetime)
    end

    create index(:game_sessions, [:session_at])
    create index(:game_sessions, [:game])
  end
end
