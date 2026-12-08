defmodule LifeTracker.MealsTest do
  use LifeTrackerWeb.DataCase, async: true

  alias LifeTracker.Scope
  alias LifeTracker.Events
  alias LifeTracker.Meals

  @today Date.utc_today()

  defp meal_attrs(overrides \\ %{}) do
    Map.merge(
      %{
        name: "Oats bowl",
        food: "oats, banana",
        meal_type: "breakfast",
        calories: 420,
        protein_g: 18.0,
        carbs_g: 60.0,
        fat_g: 9.0,
        eaten_at: DateTime.new!(@today, ~T[08:00:00], "Etc/UTC")
      },
      Map.new(overrides)
    )
  end

  describe "create_meal/2" do
    test "with valid data creates a meal owned by the scope's user" do
      scope = LifeTrackerWeb.DataCase.scope_for(LifeTrackerWeb.DataCase.register_user())

      assert {:ok, meal} = Meals.create_meal(scope, meal_attrs())
      assert meal.name == "Oats bowl"
      assert meal.meal_type == "breakfast"
      assert meal.calories == 420
      assert meal.user_id == scope.user.id
    end

    test "requires name, food, meal_type, and eaten_at" do
      scope = LifeTrackerWeb.DataCase.scope_for(LifeTrackerWeb.DataCase.register_user())

      assert {:error, changeset} = Meals.create_meal(scope, %{})

      assert errors_on(changeset) |> Map.keys() |> Enum.sort() == [
               :eaten_at,
               :food,
               :meal_type,
               :name
             ]
    end

    test "rejects an unknown meal type" do
      scope = LifeTrackerWeb.DataCase.scope_for(LifeTrackerWeb.DataCase.register_user())

      assert {:error, changeset} = Meals.create_meal(scope, meal_attrs(meal_type: "brunch"))
      assert "is invalid" in errors_on(changeset).meal_type
    end

    test "rejects out-of-range calories" do
      scope = LifeTrackerWeb.DataCase.scope_for(LifeTrackerWeb.DataCase.register_user())

      assert {:error, changeset} = Meals.create_meal(scope, meal_attrs(calories: -5))
      assert "must be greater than or equal to 0" in errors_on(changeset).calories

      assert {:error, changeset} = Meals.create_meal(scope, meal_attrs(calories: 5_000))
      assert "must be less than 5000" in errors_on(changeset).calories
    end
  end

  describe "update_meal/3 and delete_meal/2" do
    test "update_meal/3 updates fields" do
      scope = LifeTrackerWeb.DataCase.scope_for(LifeTrackerWeb.DataCase.register_user())
      {:ok, meal} = Meals.create_meal(scope, meal_attrs())

      assert {:ok, updated} =
               Meals.update_meal(scope, meal, %{calories: 500, notes: "extra portion"})

      assert updated.calories == 500
      assert updated.notes == "extra portion"
    end

    test "update_meal/3 returns the changeset for invalid values" do
      scope = LifeTrackerWeb.DataCase.scope_for(LifeTrackerWeb.DataCase.register_user())
      {:ok, meal} = Meals.create_meal(scope, meal_attrs())

      assert {:error, changeset} = Meals.update_meal(scope, meal, %{meal_type: "brunch"})
      assert "is invalid" in errors_on(changeset).meal_type
    end

    test "delete_meal/2 removes the meal" do
      scope = LifeTrackerWeb.DataCase.scope_for(LifeTrackerWeb.DataCase.register_user())
      {:ok, meal} = Meals.create_meal(scope, meal_attrs())

      assert {:ok, _} = Meals.delete_meal(scope, meal)
      assert Meals.list_meals(scope) == []
    end
  end

  describe "get_meal!/2" do
    test "returns the meal owned by the scope" do
      scope = LifeTrackerWeb.DataCase.scope_for(LifeTrackerWeb.DataCase.register_user())
      {:ok, meal} = Meals.create_meal(scope, meal_attrs())

      assert Meals.get_meal!(scope, meal.id).id == meal.id
    end

    test "raises for a missing id" do
      scope = LifeTrackerWeb.DataCase.scope_for(LifeTrackerWeb.DataCase.register_user())

      assert_raise Ecto.NoResultsError, fn -> Meals.get_meal!(scope, -1) end
    end
  end

  describe "change_meal/2" do
    test "returns a changeset" do
      scope = LifeTrackerWeb.DataCase.scope_for(LifeTrackerWeb.DataCase.register_user())
      {:ok, meal} = Meals.create_meal(scope, meal_attrs())

      assert %Ecto.Changeset{} = Meals.change_meal(meal, %{calories: 100})
    end
  end

  describe "list_meals/2" do
    test "filters by date" do
      scope = LifeTrackerWeb.DataCase.scope_for(LifeTrackerWeb.DataCase.register_user())
      yesterday = Date.add(@today, -1)

      {:ok, _} = Meals.create_meal(scope, meal_attrs())

      {:ok, _} =
        Meals.create_meal(
          scope,
          meal_attrs(
            name: "Old dinner",
            eaten_at: DateTime.new!(yesterday, ~T[20:00:00], "Etc/UTC")
          )
        )

      assert [%{name: "Oats bowl"}] = Meals.list_meals(scope, date: @today)
      assert [%{name: "Old dinner"}] = Meals.list_meals(scope, date: yesterday)
      assert length(Meals.list_meals(scope)) == 2
    end

    test "filters by meal type" do
      scope = LifeTrackerWeb.DataCase.scope_for(LifeTrackerWeb.DataCase.register_user())

      {:ok, _} = Meals.create_meal(scope, meal_attrs())
      {:ok, _} = Meals.create_meal(scope, meal_attrs(name: "Grilled fish", meal_type: "dinner"))

      assert [%{meal_type: "breakfast"}] = Meals.list_meals(scope, meal_type: "breakfast")
      assert [%{meal_type: "dinner"}] = Meals.list_meals(scope, meal_type: "dinner")
    end

    test "combines date and meal type filters" do
      scope = LifeTrackerWeb.DataCase.scope_for(LifeTrackerWeb.DataCase.register_user())

      {:ok, _} = Meals.create_meal(scope, meal_attrs())
      {:ok, _} = Meals.create_meal(scope, meal_attrs(name: "Late snack", meal_type: "snack"))

      assert [%{name: "Oats bowl"}] =
               Meals.list_meals(scope, date: @today, meal_type: "breakfast")

      assert Meals.list_meals(scope, date: Date.add(@today, -2), meal_type: "snack") == []
    end

    test "orders newest first and honours :limit" do
      scope = LifeTrackerWeb.DataCase.scope_for(LifeTrackerWeb.DataCase.register_user())

      {:ok, _} =
        Meals.create_meal(
          scope,
          meal_attrs(name: "Early", eaten_at: DateTime.new!(@today, ~T[07:00:00], "Etc/UTC"))
        )

      {:ok, _} =
        Meals.create_meal(
          scope,
          meal_attrs(name: "Late", eaten_at: DateTime.new!(@today, ~T[19:00:00], "Etc/UTC"))
        )

      assert Enum.map(Meals.list_meals(scope, date: @today), & &1.name) == ["Late", "Early"]
      assert Enum.map(Meals.list_meals(scope, date: @today, limit: 1), & &1.name) == ["Late"]
    end
  end

  describe "macronutrients/2" do
    test "sums calories and macros for the scope's meals on a day" do
      scope = LifeTrackerWeb.DataCase.scope_for(LifeTrackerWeb.DataCase.register_user())

      {:ok, _} =
        Meals.create_meal(
          scope,
          meal_attrs(name: "A", calories: 300, protein_g: 20.0, carbs_g: 40.0, fat_g: 10.0)
        )

      {:ok, _} =
        Meals.create_meal(
          scope,
          meal_attrs(name: "B", calories: 200, protein_g: 10.5, carbs_g: 25.5, fat_g: 5.5)
        )

      assert Meals.macronutrients(scope, @today) == %{
               calories: 500,
               protein_g: 30.5,
               carbs_g: 65.5,
               fat_g: 15.5
             }
    end

    test "treats nil values as zero" do
      scope = LifeTrackerWeb.DataCase.scope_for(LifeTrackerWeb.DataCase.register_user())

      {:ok, _} =
        Meals.create_meal(scope, %{
          name: "Tea",
          food: "leaves",
          meal_type: "snack",
          eaten_at: DateTime.new!(@today, ~T[10:00:00], "Etc/UTC")
        })

      assert Meals.macronutrients(scope, @today) == %{
               calories: 0,
               protein_g: 0.0,
               carbs_g: 0.0,
               fat_g: 0.0
             }
    end

    test "returns zeroes for a day with no meals" do
      scope = LifeTrackerWeb.DataCase.scope_for(LifeTrackerWeb.DataCase.register_user())

      assert Meals.macronutrients(scope, Date.add(@today, -30)) == %{
               calories: 0,
               protein_g: 0.0,
               carbs_g: 0.0,
               fat_g: 0.0
             }
    end
  end

  describe "sum_metric/4 and count_for_day/2" do
    test "sums one metric across a date range" do
      scope = LifeTrackerWeb.DataCase.scope_for(LifeTrackerWeb.DataCase.register_user())
      yesterday = Date.add(@today, -1)

      {:ok, _} = Meals.create_meal(scope, meal_attrs(protein_g: 20.0))

      {:ok, _} =
        Meals.create_meal(
          scope,
          meal_attrs(
            name: "Yesterday",
            protein_g: 15.0,
            eaten_at: DateTime.new!(yesterday, ~T[09:00:00], "Etc/UTC")
          )
        )

      {:ok, _} =
        Meals.create_meal(
          scope,
          meal_attrs(
            name: "Last month",
            protein_g: 99.0,
            eaten_at: DateTime.new!(Date.add(@today, -30), ~T[09:00:00], "Etc/UTC")
          )
        )

      assert Meals.sum_metric(scope, :protein, yesterday, @today) == 35.0
      assert Meals.sum_metric(scope, :calories, @today, @today) == 420.0
      assert Meals.metric_field(:fat) == :fat_g
    end

    test "count_for_day/2 counts meals in SQL" do
      scope = LifeTrackerWeb.DataCase.scope_for(LifeTrackerWeb.DataCase.register_user())

      {:ok, _} = Meals.create_meal(scope, meal_attrs())
      {:ok, _} = Meals.create_meal(scope, meal_attrs(name: "Snack", meal_type: "snack"))

      assert Meals.count_for_day(scope, @today) == 2
      assert Meals.count_for_day(scope, Date.add(@today, -5)) == 0
    end
  end

  describe "tenancy" do
    test "lists and aggregates only the scope's rows" do
      scope = LifeTrackerWeb.DataCase.scope_for(LifeTrackerWeb.DataCase.register_user())
      other_scope = LifeTrackerWeb.DataCase.scope_for(LifeTrackerWeb.DataCase.register_user())

      {:ok, mine} = Meals.create_meal(scope, meal_attrs())

      {:ok, theirs} =
        Meals.create_meal(
          other_scope,
          meal_attrs(name: "Someone else", calories: 900, protein_g: 50.0)
        )

      assert Meals.list_meals(scope) == [mine]
      assert Meals.list_meals(scope, date: @today) == [mine]
      assert Meals.count_for_day(scope, @today) == 1
      assert Meals.macronutrients(scope, @today).calories == 420
      assert Meals.sum_metric(scope, :calories, @today, @today) == 420.0
      assert Meals.list_meals(other_scope) == [theirs]
    end

    test "get_meal!/2, update_meal/3, and delete_meal/2 reject another user's row" do
      scope = LifeTrackerWeb.DataCase.scope_for(LifeTrackerWeb.DataCase.register_user())
      other_scope = LifeTrackerWeb.DataCase.scope_for(LifeTrackerWeb.DataCase.register_user())
      {:ok, theirs} = Meals.create_meal(other_scope, meal_attrs())

      assert_raise RuntimeError, "row does not belong to the current user", fn ->
        Meals.get_meal!(scope, theirs.id)
      end

      assert_raise RuntimeError, "row does not belong to the current user", fn ->
        Meals.update_meal(scope, theirs, %{calories: 1})
      end

      assert_raise RuntimeError, "row does not belong to the current user", fn ->
        Meals.delete_meal(scope, theirs)
      end

      assert Meals.get_meal!(other_scope, theirs.id).id == theirs.id
    end
  end

  describe "realtime events" do
    test "create/update/delete broadcast {:changed, \"meals\", action, meal}" do
      scope = LifeTrackerWeb.DataCase.scope_for(LifeTrackerWeb.DataCase.register_user())
      :ok = Events.subscribe("meals", Scope.user_id(scope))

      {:ok, meal} = Meals.create_meal(scope, meal_attrs())
      assert_receive {:changed, "meals", :created, ^meal}

      {:ok, updated} = Meals.update_meal(scope, meal, %{calories: 500})
      assert_receive {:changed, "meals", :updated, ^updated}

      {:ok, deleted} = Meals.delete_meal(scope, updated)
      assert_receive {:changed, "meals", :deleted, ^deleted}
    end
  end
end
