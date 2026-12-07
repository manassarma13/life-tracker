defmodule LifeTrackerWeb.Api.MealController do
  use LifeTrackerWeb, :controller

  alias LifeTracker.Meals

  def index(conn, params) do
    date = date_param(params["date"])

    opts =
      [limit: parse_int(params["limit"], 100)] ++
        maybe(:date, date) ++ maybe(:meal_type, params["meal_type"])

    meals = Meals.list_meals(conn.assigns.current_scope, opts)

    json(conn, %{
      items: Enum.map(meals, &meal_json/1),
      totals: Meals.macronutrients(conn.assigns.current_scope, date)
    })
  end

  def create(conn, params) do
    case Meals.create_meal(conn.assigns.current_scope, params) do
      {:ok, meal} ->
        conn |> put_status(:created) |> json(%{item: meal_json(meal)})

      {:error, changeset} ->
        conn |> put_status(:unprocessable_entity) |> json(%{errors: errors_json(changeset)})
    end
  end

  defp meal_json(meal) do
    %{
      id: meal.id,
      name: meal.name,
      meal_type: meal.meal_type,
      food: meal.food,
      calories: meal.calories,
      protein_g: meal.protein_g,
      carbs_g: meal.carbs_g,
      fat_g: meal.fat_g,
      eaten_at: meal.eaten_at
    }
  end

  defp date_param(nil) do
    Date.utc_today()
  end

  defp date_param(value) do
    case Date.from_iso8601(value) do
      {:ok, date} -> date
      _ -> Date.utc_today()
    end
  end

  defp parse_int(nil, default), do: default

  defp parse_int(value, default) do
    case Integer.parse(value) do
      {int, _} -> int
      :error -> default
    end
  end

  defp maybe(_key, nil), do: []
  defp maybe(key, value), do: [{key, value}]

  defp errors_json(changeset) do
    Ecto.Changeset.traverse_errors(changeset, fn {msg, opts} ->
      Enum.reduce(opts, msg, fn {key, value}, acc ->
        String.replace(acc, "%{#{key}}", to_string(value))
      end)
    end)
  end
end
