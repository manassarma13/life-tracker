defmodule LifeTracker.Meals do
  import Ecto.Query, warn: false

  alias LifeTracker.Events
  alias LifeTracker.Meals.Meal
  alias LifeTracker.Repo
  alias LifeTracker.Scope
  alias LifeTracker.Time

  def list_meals(%Scope{} = scope, opts \\ []) do
    date = Keyword.get(opts, :date)
    meal_type = Keyword.get(opts, :meal_type)
    limit = Keyword.get(opts, :limit, 100)

    Meal
    |> Scope.restrict(scope)
    |> where_query(date, meal_type)
    |> order_by([m], desc: m.eaten_at)
    |> limit(^limit)
    |> Repo.all()
  end

  defp where_query(query, nil, nil), do: query

  defp where_query(query, nil, meal_type) do
    where(query, [m], m.meal_type == ^meal_type)
  end

  defp where_query(query, date, meal_type) do
    {start, stop} = Time.day_window(date)

    query
    |> where([m], m.eaten_at >= ^start and m.eaten_at <= ^stop)
    |> where_query(nil, meal_type)
  end

  def get_meal!(%Scope{} = scope, id) do
    meal = Repo.get!(Meal, id)
    Scope.assert_owner(meal, scope)
    meal
  end

  def create_meal(%Scope{} = scope, attrs \\ %{}) do
    result =
      %Meal{}
      |> Meal.changeset(attrs)
      |> Ecto.Changeset.put_change(:user_id, Scope.user_id(scope))
      |> Repo.insert()

    case result do
      {:ok, meal} ->
        Events.broadcast("meals", Scope.user_id(scope), :created, meal)
        {:ok, meal}

      {:error, changeset} ->
        {:error, changeset}
    end
  end

  def update_meal(%Scope{} = scope, %Meal{} = meal, attrs) do
    Scope.assert_owner(meal, scope)

    case meal |> Meal.changeset(attrs) |> Repo.update() do
      {:ok, updated} ->
        Events.broadcast("meals", Scope.user_id(scope), :updated, updated)
        {:ok, updated}

      {:error, changeset} ->
        {:error, changeset}
    end
  end

  def delete_meal(%Scope{} = scope, %Meal{} = meal) do
    Scope.assert_owner(meal, scope)
    {:ok, deleted} = Repo.delete(meal)
    Events.broadcast("meals", Scope.user_id(scope), :deleted, deleted)
    {:ok, deleted}
  end

  def change_meal(%Meal{} = meal, attrs \\ %{}) do
    Meal.changeset(meal, attrs)
  end

  @doc "Aggregates macros in SQL instead of summing in Elixir. `nil` date means all days."
  def macronutrients(%Scope{} = scope, date \\ Date.utc_today()) do
    Meal
    |> Scope.restrict(scope)
    |> where_day(date)
    |> select([m], %{
      calories: coalesce(sum(coalesce(m.calories, 0)), 0),
      protein_g: coalesce(sum(coalesce(m.protein_g, 0.0)), 0.0),
      carbs_g: coalesce(sum(coalesce(m.carbs_g, 0.0)), 0.0),
      fat_g: coalesce(sum(coalesce(m.fat_g, 0.0)), 0.0)
    })
    |> Repo.one()
    |> normalize_totals()
  end

  @metric_fields %{
    "calories" => :calories,
    "protein" => :protein_g,
    "carbs" => :carbs_g,
    "fat" => :fat_g,
    calories: :calories,
    protein: :protein_g,
    carbs: :carbs_g,
    fat: :fat_g
  }

  def metric_field(metric), do: Map.fetch!(@metric_fields, metric)

  @doc "Sums a single macro across a date range, in SQL."
  def sum_metric(%Scope{} = scope, metric, start_date, stop_date) do
    start = elem(Time.day_window(start_date), 0)
    stop = elem(Time.day_window(stop_date), 1)
    field = metric_field(metric)

    Meal
    |> Scope.restrict(scope)
    |> where([m], m.eaten_at >= ^start and m.eaten_at <= ^stop)
    |> select([m], sum(coalesce(field(m, ^field), 0.0)))
    |> Repo.one()
    |> case do
      nil -> 0.0
      total -> total * 1.0
    end
  end

  defp where_day(query, nil), do: query

  defp where_day(query, date) do
    {start, stop} = Time.day_window(date)
    where(query, [m], m.eaten_at >= ^start and m.eaten_at <= ^stop)
  end

  defp normalize_totals(nil), do: %{calories: 0, protein_g: 0.0, carbs_g: 0.0, fat_g: 0.0}
  defp normalize_totals(totals), do: totals

  @doc "Meal count for a day, counted in SQL."
  def count_for_day(%Scope{} = scope, date \\ Date.utc_today()) do
    {start, stop} = Time.day_window(date)

    Meal
    |> Scope.restrict(scope)
    |> where([m], m.eaten_at >= ^start and m.eaten_at <= ^stop)
    |> select([m], count(m.id))
    |> Repo.one()
  end
end
