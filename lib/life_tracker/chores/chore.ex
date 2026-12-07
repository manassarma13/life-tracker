defmodule LifeTracker.Chores.Chore do
  use Ecto.Schema
  import Ecto.Changeset

  @frequencies ~w(daily weekly monthly as_needed)
  @statuses ~w(pending done)

  schema "chores" do
    field :title, :string
    field :area, :string
    field :frequency, :string
    field :duration_min, :integer, default: 15
    field :recurring, :boolean, default: true
    field :status, :string, default: "pending"
    field :last_done_at, :utc_datetime
    field :due_at, :utc_datetime

    field :user_id, :integer

    timestamps(type: :utc_datetime)
  end

  def changeset(chore, attrs) do
    chore
    |> cast(attrs, [
      :title,
      :area,
      :frequency,
      :duration_min,
      :recurring,
      :status,
      :last_done_at,
      :due_at
    ])
    |> validate_required([:title, :frequency, :duration_min, :status])
    |> validate_length(:title, max: 120)
    |> validate_inclusion(:frequency, @frequencies)
    |> validate_inclusion(:status, @statuses)
    |> validate_number(:duration_min, greater_than: 0, less_than: 600)
  end

  def frequencies, do: @frequencies
  def statuses, do: @statuses

  def next_due(nil, frequency) do
    now = DateTime.utc_now()
    add_interval(now, frequency)
  end

  def next_due(%DateTime{} = from, frequency) do
    add_interval(from, frequency)
  end

  defp add_interval(dt, "daily"), do: DateTime.add(dt, 24 * 3600, :second)
  defp add_interval(dt, "weekly"), do: DateTime.add(dt, 7 * 24 * 3600, :second)
  defp add_interval(dt, "monthly"), do: DateTime.add(dt, 30 * 24 * 3600, :second)
  defp add_interval(_dt, _), do: nil

  def overdue?(%__MODULE__{status: "done"}), do: false
  def overdue?(%__MODULE__{due_at: nil}), do: false
  def overdue?(%__MODULE__{due_at: due}), do: DateTime.compare(due, DateTime.utc_now()) == :lt
end
