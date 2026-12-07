defmodule LifeTracker.Office.Project do
  use Ecto.Schema
  import Ecto.Changeset

  @statuses ~w(todo in_progress blocked done)
  @priorities ~w(low medium high)

  schema "projects" do
    field :name, :string
    field :description, :string
    field :status, :string
    field :priority, :string
    field :due_date, :date
    field :hours_logged, :float, default: 0.0

    field :user_id, :integer

    timestamps(type: :utc_datetime)
  end

  def changeset(project, attrs) do
    project
    |> cast(attrs, [:name, :description, :status, :priority, :due_date, :hours_logged])
    |> validate_required([:name, :status, :priority])
    |> validate_length(:name, max: 120)
    |> validate_inclusion(:status, @statuses)
    |> validate_inclusion(:priority, @priorities)
    |> validate_number(:hours_logged, greater_than_or_equal_to: 0)
  end

  def statuses, do: @statuses
  def priorities, do: @priorities

  def overdue?(%__MODULE__{due_date: nil}), do: false

  def overdue?(%__MODULE__{due_date: due, status: status}) do
    status != "done" && Date.compare(due, Date.utc_today()) == :lt
  end
end
