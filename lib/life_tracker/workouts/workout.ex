defmodule LifeTracker.Workouts.Workout do
  use Ecto.Schema
  import Ecto.Changeset

  @disciplines ~w(strength cardio mobility swimming yoga)
  @intensities ~w(low moderate high)

  schema "workouts" do
    field :name, :string
    field :discipline, :string
    field :duration_min, :integer
    field :intensity, :string
    field :calories_burned, :integer
    field :muscle_group, :string
    field :notes, :string
    field :workout_at, :utc_datetime

    field :user_id, :integer

    timestamps(type: :utc_datetime)
  end

  def changeset(workout, attrs) do
    workout
    |> cast(attrs, [
      :name,
      :discipline,
      :duration_min,
      :intensity,
      :calories_burned,
      :muscle_group,
      :notes,
      :workout_at
    ])
    |> validate_required([:name, :discipline, :duration_min, :intensity, :workout_at])
    |> validate_length(:name, max: 120)
    |> validate_inclusion(:discipline, @disciplines)
    |> validate_inclusion(:intensity, @intensities)
    |> validate_number(:duration_min, greater_than: 0, less_than: 600)
    |> validate_number(:calories_burned, greater_than_or_equal_to: 0)
  end

  def disciplines, do: @disciplines
  def intensities, do: @intensities
end
