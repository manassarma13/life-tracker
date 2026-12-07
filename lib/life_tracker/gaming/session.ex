defmodule LifeTracker.Gaming.Session do
  use Ecto.Schema
  import Ecto.Changeset

  @outcomes ~w(win loss draw none)
  @platforms ~w(pc console handheld mobile)

  schema "game_sessions" do
    field :game, :string
    field :platform, :string
    field :duration_min, :integer
    field :outcome, :string, default: "none"
    field :score, :integer
    field :notes, :string
    field :session_at, :utc_datetime

    field :user_id, :integer

    timestamps(type: :utc_datetime)
  end

  def changeset(session, attrs) do
    session
    |> cast(attrs, [:game, :platform, :duration_min, :outcome, :score, :notes, :session_at])
    |> validate_required([:game, :platform, :duration_min, :session_at])
    |> validate_length(:game, max: 120)
    |> validate_inclusion(:platform, @platforms)
    |> validate_inclusion(:outcome, @outcomes)
    |> validate_number(:duration_min, greater_than: 0, less_than: 600)
    |> validate_number(:score, greater_than_or_equal_to: 0)
  end

  def outcomes, do: @outcomes
  def platforms, do: @platforms
end
