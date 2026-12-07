defmodule LifeTracker.Meals.Meal do
  use Ecto.Schema
  import Ecto.Changeset

  @meal_types ~w(breakfast lunch dinner snack)

  schema "meals" do
    field :name, :string
    field :food, :string
    field :meal_type, :string
    field :calories, :integer
    field :protein_g, :float
    field :carbs_g, :float
    field :fat_g, :float
    field :notes, :string
    field :eaten_at, :utc_datetime

    field :user_id, :integer

    timestamps(type: :utc_datetime)
  end

  def changeset(meal, attrs) do
    meal
    |> cast(attrs, [
      :name,
      :food,
      :meal_type,
      :calories,
      :protein_g,
      :carbs_g,
      :fat_g,
      :notes,
      :eaten_at
    ])
    |> validate_required([:name, :food, :meal_type, :eaten_at])
    |> validate_length(:name, max: 120)
    |> validate_length(:food, max: 120)
    |> validate_inclusion(:meal_type, @meal_types)
    |> validate_number(:calories, greater_than_or_equal_to: 0, less_than: 5_000)
    |> validate_number(:protein_g, greater_than_or_equal_to: 0)
    |> validate_number(:carbs_g, greater_than_or_equal_to: 0)
    |> validate_number(:fat_g, greater_than_or_equal_to: 0)
  end

  def meal_types, do: @meal_types
end
