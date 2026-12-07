defmodule LifeTracker.Repo.Migrations.CreateTracks do
  use Ecto.Migration

  def change do
    create table(:tracks) do
      add :title, :string, null: false
      add :artist, :string, null: false
      add :album, :string
      add :genre, :string
      add :duration_sec, :integer, null: false, default: 210
      add :rating, :integer, null: false, default: 0
      add :play_count, :integer, null: false, default: 1
      add :favorite, :boolean, null: false, default: false
      add :listened_at, :utc_datetime, null: false

      timestamps(type: :utc_datetime)
    end

    create index(:tracks, [:listened_at])
    create index(:tracks, [:genre])
  end
end
