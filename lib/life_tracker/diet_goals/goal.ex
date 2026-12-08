defmodule LifeTracker.DietGoals.Goal do
  use Ecto.Schema
  import Ecto.Changeset

  @metrics ~w(calories protein carbs fat)
  @periods ~w(daily weekly)

  schema "diet_goals" do
    field :name, :string
    field :metric, :string
    field :target, :float
    field :unit, :string
    field :period, :string
    field :start_date, :date
    field :end_date, :date
    field :active, :boolean, default: true

    field :user_id, :integer

    timestamps(type: :utc_datetime)
  end

  def changeset(goal, attrs) do
    goal
    |> cast(attrs, [:name, :metric, :target, :unit, :period, :start_date, :end_date, :active])
    |> validate_required([:name, :metric, :target, :unit, :period, :start_date])
    |> validate_length(:name, max: 80)
    |> validate_inclusion(:metric, @metrics)
    |> validate_inclusion(:period, @periods)
    |> validate_number(:target, greater_than: 0)
    |> unique_constraint(:name, name: :diet_goals_user_id_name_index)
    |> validate_end_date()
  end

  defp validate_end_date(changeset) do
    case Ecto.Changeset.get_field(changeset, :end_date) do
      nil ->
        changeset

      end_date ->
        case Date.compare(Ecto.Changeset.get_field(changeset, :start_date), end_date) do
          :lt -> changeset
          _ -> add_error(changeset, :end_date, "must be after the start date")
        end
    end
  end

  def metrics, do: @metrics
  def periods, do: @periods
end
