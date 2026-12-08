defmodule LifeTracker.Vitals do
  import Ecto.Query, warn: false

  alias LifeTracker.Events
  alias LifeTracker.Repo
  alias LifeTracker.Scope
  alias LifeTracker.Time
  alias LifeTracker.Vitals.Vital

  def list_vitals(%Scope{} = scope, opts \\ []) do
    metric = Keyword.get(opts, :metric)
    limit = Keyword.get(opts, :limit, 200)

    Vital
    |> Scope.restrict(scope)
    |> where_query(metric)
    |> order_by([v], desc: v.taken_at)
    |> limit(^limit)
    |> Repo.all()
  end

  defp where_query(query, nil), do: query
  defp where_query(query, metric), do: where(query, [v], v.metric == ^metric)

  def latest_reading(%Scope{} = scope, metric, date \\ Date.utc_today()) do
    {start, stop} = Time.day_window(date)

    Vital
    |> Scope.restrict(scope)
    |> where([v], v.metric == ^metric and v.taken_at >= ^start and v.taken_at <= ^stop)
    |> order_by([v], desc: v.taken_at)
    |> limit(1)
    |> Repo.one()
  end

  def series(%Scope{} = scope, metric, days \\ 14) do
    stop = Date.utc_today()
    start = Date.add(stop, -days + 1)
    start_dt = elem(Time.day_window(start), 0)

    stop_dt = elem(Time.day_window(stop), 1)

    Vital
    |> Scope.restrict(scope)
    |> where([v], v.metric == ^metric and v.taken_at >= ^start_dt and v.taken_at <= ^stop_dt)
    |> order_by([v], asc: v.taken_at)
    |> Repo.all()
  end

  @doc "Average reading for a metric over the last `days`, computed in SQL."
  def average(%Scope{} = scope, metric, days \\ 14) do
    stop = Date.utc_today()
    start = Date.add(stop, -days + 1)
    start_dt = elem(Time.day_window(start), 0)
    stop_dt = elem(Time.day_window(stop), 1)

    Vital
    |> Scope.restrict(scope)
    |> where([v], v.metric == ^metric and v.taken_at >= ^start_dt and v.taken_at <= ^stop_dt)
    |> select([v], avg(v.value))
    |> Repo.one()
  end

  def get_vital!(%Scope{} = scope, id) do
    vital = Repo.get!(Vital, id)
    Scope.assert_owner(vital, scope)
    vital
  end

  def create_vital(%Scope{} = scope, attrs \\ %{}) do
    result =
      %Vital{}
      |> Vital.changeset(attrs)
      |> Ecto.Changeset.put_change(:user_id, Scope.user_id(scope))
      |> Repo.insert()

    case result do
      {:ok, vital} ->
        Events.broadcast("vitals", Scope.user_id(scope), :created, vital)
        {:ok, vital}

      {:error, changeset} ->
        {:error, changeset}
    end
  end

  def update_vital(%Scope{} = scope, %Vital{} = vital, attrs) do
    Scope.assert_owner(vital, scope)

    case vital |> Vital.changeset(attrs) |> Repo.update() do
      {:ok, updated} ->
        Events.broadcast("vitals", Scope.user_id(scope), :updated, updated)
        {:ok, updated}

      {:error, changeset} ->
        {:error, changeset}
    end
  end

  def delete_vital(%Scope{} = scope, %Vital{} = vital) do
    Scope.assert_owner(vital, scope)
    {:ok, deleted} = Repo.delete(vital)
    Events.broadcast("vitals", Scope.user_id(scope), :deleted, deleted)
    {:ok, deleted}
  end

  def change_vital(%Vital{} = vital, attrs \\ %{}) do
    Vital.changeset(vital, attrs)
  end
end
