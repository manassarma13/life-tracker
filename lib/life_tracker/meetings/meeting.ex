defmodule LifeTracker.Meetings.Meeting do
  use Ecto.Schema
  import Ecto.Changeset

  @statuses ~w(scheduled completed cancelled)

  schema "meetings" do
    field :title, :string
    field :agenda, :string
    field :outcome, :string
    field :attendees, {:array, :string}, default: []
    field :location, :string
    field :duration_min, :integer, default: 30
    field :status, :string, default: "scheduled"
    field :meeting_at, :utc_datetime

    field :user_id, :integer

    timestamps(type: :utc_datetime)
  end

  def changeset(meeting, attrs) do
    meeting
    |> cast(attrs, [
      :title,
      :agenda,
      :outcome,
      :attendees,
      :location,
      :duration_min,
      :status,
      :meeting_at
    ])
    |> validate_required([:title, :duration_min, :status, :meeting_at])
    |> validate_length(:title, max: 120)
    |> validate_inclusion(:status, @statuses)
    |> validate_number(:duration_min, greater_than: 0, less_than: 480)
    |> normalize_attendees()
  end

  defp normalize_attendees(changeset) do
    case Ecto.Changeset.get_field(changeset, :attendees) do
      nil -> changeset
      list -> change(changeset, attendees: Enum.map(list, &String.trim/1))
    end
  end

  def statuses, do: @statuses
end
