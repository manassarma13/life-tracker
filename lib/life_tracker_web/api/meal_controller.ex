defmodule LifeTrackerWeb.Api.MealController do
  use LifeTrackerWeb, :controller

  alias LifeTracker.Meals
  import LifeTrackerWeb.Api.Params

  def index(conn, params) do
    date = date_param(params["date"])

    opts =
      [limit: clamp_limit(params["limit"])] ++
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
end
