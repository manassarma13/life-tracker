defmodule LifeTracker.Workouts do
  import Ecto.Query, warn: false

  alias LifeTracker.Events
  alias LifeTracker.Repo
  alias LifeTracker.Scope
  alias LifeTracker.Time
  alias LifeTracker.Workouts.Workout

  def list_workouts(%Scope{} = scope, opts \\ []) do
    date = Keyword.get(opts, :date)
    discipline = Keyword.get(opts, :discipline)
    limit = Keyword.get(opts, :limit, 100)

    Workout
    |> Scope.restrict(scope)
    |> where_query(date, discipline)
    |> order_by([w], desc: w.workout_at)
    |> limit(^limit)
    |> Repo.all()
  end

  defp where_query(query, nil, nil), do: query

  defp where_query(query, nil, discipline) do
    where(query, [w], w.discipline == ^discipline)
  end

  defp where_query(query, date, discipline) do
    {start, stop} = Time.day_window(date)

    query
    |> where([w], w.workout_at >= ^start and w.workout_at <= ^stop)
    |> where_query(nil, discipline)
  end

  def get_workout!(%Scope{} = scope, id) do
    workout = Repo.get!(Workout, id)
    Scope.assert_owner(workout, scope)
    workout
  end

  def create_workout(%Scope{} = scope, attrs \\ %{}) do
    result =
      %Workout{}
      |> Workout.changeset(attrs)
      |> Ecto.Changeset.put_change(:user_id, Scope.user_id(scope))
      |> Repo.insert()

    case result do
      {:ok, workout} ->
        Events.broadcast("workouts", Scope.user_id(scope), :created, workout)
        {:ok, workout}

      {:error, changeset} ->
        {:error, changeset}
    end
  end

  def update_workout(%Scope{} = scope, %Workout{} = workout, attrs) do
    Scope.assert_owner(workout, scope)

    case workout |> Workout.changeset(attrs) |> Repo.update() do
      {:ok, updated} ->
        Events.broadcast("workouts", Scope.user_id(scope), :updated, updated)
        {:ok, updated}

      {:error, changeset} ->
        {:error, changeset}
    end
  end

  def delete_workout(%Scope{} = scope, %Workout{} = workout) do
    Scope.assert_owner(workout, scope)
    {:ok, deleted} = Repo.delete(workout)
    Events.broadcast("workouts", Scope.user_id(scope), :deleted, deleted)
    {:ok, deleted}
  end

  def change_workout(%Workout{} = workout, attrs \\ %{}) do
    Workout.changeset(workout, attrs)
  end

  def total_minutes(workouts),
    do: Enum.reduce(workouts, 0, fn w, acc -> acc + (w.duration_min || 0) end)

  @doc "Sums training minutes for the week containing `date`, in SQL."
  def weekly_minutes(%Scope{} = scope, date \\ Date.utc_today()) do
    {_start, _stop, start_dt, stop_dt} = Time.week_window(date)

    Workout
    |> Scope.restrict(scope)
    |> where([w], w.workout_at >= ^start_dt and w.workout_at <= ^stop_dt)
    |> select([w], sum(coalesce(w.duration_min, 0)))
    |> Repo.one()
    |> case do
      nil -> 0
      minutes -> minutes
    end
  end

  def week_dates(date \\ Date.utc_today()) do
    {start, stop, _, _} = Time.week_window(date)
    {start, stop}
  end

  @doc "Session count and minutes for a single day, in SQL."
  def day_stats(%Scope{} = scope, date \\ Date.utc_today()) do
    {start, stop} = Time.day_window(date)

    Workout
    |> Scope.restrict(scope)
    |> where([w], w.workout_at >= ^start and w.workout_at <= ^stop)
    |> select([w], %{count: count(w.id), minutes: coalesce(sum(coalesce(w.duration_min, 0)), 0)})
    |> Repo.one()
    |> case do
      nil -> %{count: 0, minutes: 0}
      stats -> %{count: stats.count, minutes: stats.minutes}
    end
  end
end
