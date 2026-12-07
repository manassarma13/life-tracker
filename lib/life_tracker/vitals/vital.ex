defmodule LifeTracker.Vitals.Vital do
  use Ecto.Schema
  import Ecto.Changeset

  @metrics ~w(weight resting_hr sleep_hours steps body_fat systolic diastolic mood)

  schema "vitals" do
    field :metric, :string
    field :value, :float
    field :unit, :string
    field :notes, :string
    field :taken_at, :utc_datetime

    field :user_id, :integer

    timestamps(type: :utc_datetime)
  end

  def changeset(vital, attrs) do
    vital
    |> cast(attrs, [:metric, :value, :unit, :notes, :taken_at])
    |> validate_required([:metric, :value, :taken_at])
    |> validate_inclusion(:metric, @metrics)
    |> validate_number(:value, greater_than_or_equal_to: 0, less_than: 100_000)
    |> validate_length(:unit, max: 20)
  end

  def metrics, do: @metrics

  def default_unit("weight"), do: "kg"
  def default_unit("resting_hr"), do: "bpm"
  def default_unit("sleep_hours"), do: "h"
  def default_unit("steps"), do: "steps"
  def default_unit("body_fat"), do: "%"
  def default_unit("systolic"), do: "mmHg"
  def default_unit("diastolic"), do: "mmHg"
  def default_unit("mood"), do: "1-5"
  def default_unit(_), do: ""
end
