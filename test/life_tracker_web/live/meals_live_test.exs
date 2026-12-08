defmodule LifeTrackerWeb.MealsLiveTest do
  use LifeTrackerWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  alias LifeTracker.Meals

  @today Date.utc_today()

  setup %{conn: conn} do
    user = LifeTrackerWeb.DataCase.register_user()
    %{conn: log_in_user(conn, user), user: user, scope: LifeTrackerWeb.DataCase.scope_for(user)}
  end

  defp eaten_at(date, time \\ ~T[08:00:00]) do
    date |> DateTime.new!(time, "Etc/UTC") |> DateTime.to_iso8601()
  end

  defp stat(view, label) do
    html = view |> element(~s(.lt-stat[data-label="#{label}"] .lt-stat__value)) |> render()
    [_, value] = Regex.run(~r{<strong[^>]*>(.*?)</strong>}, html)
    value
  end

  defp item?(view, name) do
    has_element?(view, "#meal-items .lt-item__title", name)
  end

  defp item_title(view, name) do
    view |> element("#meal-items .lt-item__title", name) |> render()
  end

  defp open_editor(view) do
    _html = view |> element(~s(button[phx-click="new"])) |> render_click()
    view
  end

  test "renders the page with its key elements", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/meals")

    assert has_element?(view, "#meal-filters")
    assert has_element?(view, "#meal-items")
    assert has_element?(view, ~s(button[phx-click="new"]))
    assert stat(view, "Meals") == "0"
    assert has_element?(view, ".lt-empty-state")
    refute has_element?(view, "#meal-editor")
  end

  test "creates a meal through the form", %{conn: conn, scope: scope} do
    {:ok, view, _html} = live(conn, ~p"/meals")

    view = open_editor(view)
    assert has_element?(view, "#meal-editor")
    assert has_element?(view, "#meal-form")

    html =
      view
      |> form("#meal-form",
        meal: %{
          name: "Oats bowl",
          food: "oats, banana",
          meal_type: "lunch",
          calories: "420",
          protein_g: "18.0",
          carbs_g: "60.0",
          fat_g: "9.0",
          eaten_at: eaten_at(@today, ~T[12:30:00])
        }
      )
      |> render_submit()

    assert html =~ "Meal logged"
    assert item_title(view, "Oats bowl") =~ "Oats bowl"
    assert stat(view, "Meals") == "1"
    assert stat(view, "Calories") == "420"
    refute has_element?(view, "#meal-editor")

    assert %Meals.Meal{name: "Oats bowl", meal_type: "lunch", calories: 420} =
             Meals.list_meals(scope, date: @today) |> hd()
  end

  test "shows validation errors and keeps the editor open", %{conn: conn, scope: scope} do
    {:ok, view, _html} = live(conn, ~p"/meals")

    view = open_editor(view)

    html =
      view
      |> form("#meal-form",
        meal: %{
          name: "",
          food: "oats",
          meal_type: "lunch",
          calories: "6000",
          eaten_at: eaten_at(@today)
        }
      )
      |> render_submit()

    assert html =~ "Could not log meal"
    assert has_element?(view, "#meal-editor")
    assert has_element?(view, "#meal-form .lt-field__error", "can't be blank")

    changed =
      view
      |> form("#meal-form", meal: %{name: "Oats bowl"})
      |> render_change()

    assert changed =~ "Could not log meal"
    assert has_element?(view, "#meal-editor")
    assert Meals.list_meals(scope, date: @today) == []
  end

  test "edits and saves an existing meal", %{conn: conn, scope: scope} do
    {:ok, meal} =
      Meals.create_meal(scope, %{
        name: "Dinner plate",
        food: "rice, chicken",
        meal_type: "dinner",
        calories: 700,
        protein_g: 30.0,
        carbs_g: 80.0,
        fat_g: 12.0,
        eaten_at: DateTime.new!(@today, ~T[20:00:00], "Etc/UTC")
      })

    {:ok, view, _html} = live(conn, ~p"/meals")

    assert stat(view, "Calories") == "700"

    _html = view |> element(~s(button[phx-click="edit"])) |> render_click()
    assert has_element?(view, "#meal-editor")
    assert has_element?(view, "#meal-form")

    html =
      view
      |> form("#meal-form",
        meal: %{
          name: "Dinner plate",
          food: "rice, chicken",
          meal_type: "dinner",
          calories: "950",
          protein_g: "42.5",
          carbs_g: "80.0",
          fat_g: "12.0",
          eaten_at: eaten_at(@today, ~T[20:00:00])
        }
      )
      |> render_submit()

    assert html =~ "Meal updated"
    assert stat(view, "Calories") == "950"
    assert has_element?(view, "#meal-items .lt-item__sub", "42.5g protein")
    refute has_element?(view, "#meal-editor")

    assert %{calories: 950, protein_g: 42.5} = Meals.get_meal!(scope, meal.id)
  end

  test "cancel closes the editor without saving", %{conn: conn, scope: scope} do
    {:ok, view, _html} = live(conn, ~p"/meals")

    view = open_editor(view)
    assert has_element?(view, "#meal-editor")

    html = view |> element(~s(button[phx-click="cancel"])) |> render_click()

    assert html =~ "Log meal"
    refute has_element?(view, "#meal-editor")
    assert Meals.list_meals(scope, date: @today) == []
  end

  test "deletes a meal", %{conn: conn, scope: scope} do
    {:ok, meal} =
      Meals.create_meal(scope, %{
        name: "Late snack",
        food: "yogurt",
        meal_type: "snack",
        calories: 250,
        eaten_at: DateTime.new!(@today, ~T[21:00:00], "Etc/UTC")
      })

    {:ok, view, _html} = live(conn, ~p"/meals")

    assert stat(view, "Meals") == "1"

    html = view |> element(~s(button[phx-click="delete"])) |> render_click()

    assert html =~ "Meal deleted"
    assert stat(view, "Meals") == "0"
    refute item?(view, "Late snack")
    assert Meals.list_meals(scope) == []
    assert_raise Ecto.NoResultsError, fn -> Meals.get_meal!(scope, meal.id) end
  end

  test "filters by meal type", %{conn: conn, scope: scope} do
    {:ok, _} =
      Meals.create_meal(scope, %{
        name: "Morning oats",
        food: "oats",
        meal_type: "breakfast",
        calories: 300,
        eaten_at: DateTime.new!(@today, ~T[07:00:00], "Etc/UTC")
      })

    {:ok, _} =
      Meals.create_meal(scope, %{
        name: "Evening bowl",
        food: "rice",
        meal_type: "dinner",
        calories: 600,
        eaten_at: DateTime.new!(@today, ~T[20:00:00], "Etc/UTC")
      })

    {:ok, view, _html} = live(conn, ~p"/meals")

    assert stat(view, "Meals") == "2"

    _html = view |> element("#meal-filters button", "Breakfast") |> render_click()

    assert item?(view, "Morning oats")
    refute item?(view, "Evening bowl")
    assert stat(view, "Meals") == "1"

    _html = view |> element("#meal-filters button", "All meals") |> render_click()

    assert item?(view, "Morning oats")
    assert item?(view, "Evening bowl")
    assert stat(view, "Meals") == "2"
  end

  test "switches between today and all days", %{conn: conn, scope: scope} do
    yesterday = Date.add(@today, -1)

    {:ok, _} =
      Meals.create_meal(scope, %{
        name: "Yesterday dinner",
        food: "rice",
        meal_type: "dinner",
        calories: 700,
        eaten_at: DateTime.new!(yesterday, ~T[20:00:00], "Etc/UTC")
      })

    {:ok, _} =
      Meals.create_meal(scope, %{
        name: "Today breakfast",
        food: "oats",
        meal_type: "breakfast",
        calories: 300,
        eaten_at: DateTime.new!(@today, ~T[07:00:00], "Etc/UTC")
      })

    {:ok, view, _html} = live(conn, ~p"/meals")

    assert stat(view, "Meals") == "1"
    assert stat(view, "Calories") == "300"
    refute item?(view, "Yesterday dinner")

    _html = view |> element("#meal-filters button", "All days") |> render_click()

    assert item?(view, "Yesterday dinner")
    assert item?(view, "Today breakfast")
    assert stat(view, "Meals") == "2"
    assert stat(view, "Calories") == "1000"

    _html = view |> element("#meal-filters button", "Today") |> render_click()

    assert item?(view, "Today breakfast")
    refute item?(view, "Yesterday dinner")
    assert stat(view, "Meals") == "1"
  end

  test "refreshes when another process logs a meal", %{conn: conn, scope: scope} do
    {:ok, view, _html} = live(conn, ~p"/meals")

    {:ok, _} =
      Meals.create_meal(scope, %{
        name: "Side snack",
        food: "apple",
        meal_type: "snack",
        calories: 120,
        eaten_at: DateTime.new!(@today, ~T[15:00:00], "Etc/UTC")
      })

    _ = :sys.get_state(view.pid)

    assert item_title(view, "Side snack") =~ "Side snack"
    assert stat(view, "Meals") == "1"
  end
end
