defmodule LifeTracker.DietGoals do
  import Ecto.Query, warn: false

  alias LifeTracker.DietGoals.Goal
  alias LifeTracker.Events
  alias LifeTracker.Meals
  alias LifeTracker.Repo
  alias LifeTracker.Scope
  alias LifeTracker.Time

  def list_goals(%Scope{} = scope, opts \\ []) do
    active = Keyword.get(opts, :active)

    Goal
    |> Scope.restrict(scope)
    |> where_query(active)
    |> order_by([g], asc: g.name)
    |> Repo.all()
  end

  defp where_query(query, nil), do: query
  defp where_query(query, active), do: where(query, [g], g.active == ^active)

  def get_goal!(%Scope{} = scope, id) do
    goal = Repo.get!(Goal, id)
    Scope.assert_owner(goal, scope)
    goal
  end

  def create_goal(%Scope{} = scope, attrs \\ %{}) do
    result =
      %Goal{}
      |> Goal.changeset(attrs)
      |> Ecto.Changeset.put_change(:user_id, Scope.user_id(scope))
      |> Repo.insert()

    case result do
      {:ok, goal} ->
        Events.broadcast("diet_goals", Scope.user_id(scope), :created, goal)
        {:ok, goal}

      {:error, changeset} ->
        {:error, changeset}
    end
  end

  def upsert_goal(%Scope{} = scope, attrs) do
    name = Map.get(attrs, "name") || Map.get(attrs, :name)

    existing =
      name &&
        Goal
        |> Scope.restrict(scope)
        |> where([g], g.name == ^name)
        |> Repo.one()

    if existing, do: update_goal(scope, existing, attrs), else: create_goal(scope, attrs)
  end

  def update_goal(%Scope{} = scope, %Goal{} = goal, attrs) do
    Scope.assert_owner(goal, scope)

    case goal |> Goal.changeset(attrs) |> Repo.update() do
      {:ok, updated} ->
        Events.broadcast("diet_goals", Scope.user_id(scope), :updated, updated)
        {:ok, updated}

      {:error, changeset} ->
        {:error, changeset}
    end
  end

  def delete_goal(%Scope{} = scope, %Goal{} = goal) do
    Scope.assert_owner(goal, scope)
    {:ok, deleted} = Repo.delete(goal)
    Events.broadcast("diet_goals", Scope.user_id(scope), :deleted, deleted)
    {:ok, deleted}
  end

  def change_goal(%Goal{} = goal, attrs \\ %{}) do
    Goal.changeset(goal, attrs)
  end

  def window_for(%Goal{period: "weekly"}, date) do
    {start, stop, _, _} = Time.week_window(date)
    {start, stop}
  end

  def window_for(%Goal{}, date), do: {date, date}

  def progress(%Scope{} = scope, %Goal{} = goal, date \\ Date.utc_today()) do
    {start, stop} = window_for(goal, date)
    total = Meals.sum_metric(scope, goal.metric, start, stop)
    pct = if goal.target > 0, do: min(total / goal.target * 100, 100.0), else: 0.0

    %{goal: goal, total: total, target: goal.target, percent: pct, window: {start, stop}}
  end
end
