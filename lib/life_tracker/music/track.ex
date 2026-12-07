defmodule LifeTracker.Music.Track do
  use Ecto.Schema
  import Ecto.Changeset

  schema "tracks" do
    field :title, :string
    field :artist, :string
    field :album, :string
    field :genre, :string
    field :duration_sec, :integer, default: 210
    field :rating, :integer, default: 0
    field :play_count, :integer, default: 1
    field :favorite, :boolean, default: false
    field :listened_at, :utc_datetime

    field :user_id, :integer

    timestamps(type: :utc_datetime)
  end

  def changeset(track, attrs) do
    track
    |> cast(attrs, [
      :title,
      :artist,
      :album,
      :genre,
      :duration_sec,
      :rating,
      :play_count,
      :favorite,
      :listened_at
    ])
    |> validate_required([:title, :artist, :duration_sec, :listened_at])
    |> validate_length(:title, max: 120)
    |> validate_length(:artist, max: 120)
    |> validate_number(:duration_sec, greater_than: 0, less_than: 3600)
    |> validate_number(:rating, greater_than_or_equal_to: 0, less_than_or_equal_to: 5)
    |> validate_number(:play_count, greater_than_or_equal_to: 0)
  end

  def activity(%__MODULE__{rating: rating, play_count: plays}) do
    cond do
      rating >= 4 -> "heavy"
      plays >= 5 -> "active"
      true -> "light"
    end
  end
end
