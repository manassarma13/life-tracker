defmodule LifeTracker.DietGoalsTest do
  use LifeTrackerWeb.DataCase, async: true

  alias LifeTracker.Scope
  alias LifeTracker.DietGoals
  alias LifeTracker.DietGoals.Goal
  alias LifeTracker.Events
  alias LifeTracker.Meals

  @today Date.utc_today()

  defp goal_attrs(overrides \\ %{}) do
    Map.merge(
      %{
        name: "Calorie cap",
        metric: "calories",
        target: 2_200.0,
        unit: "kcal",
        period: "daily",
        start_date: @today,
        end_date: Date.add(@today, 30),
        active: true
      },
      Map.new(overrides)
    )
  end

  defp meal(scope, overrides) do
    {:ok, _} =
      Meals.create_meal(
        scope,
        Map.merge(
          %{
            name: "Meal",
            food: "rice",
            meal_type: "lunch",
            calories: 600,
            eaten_at: DateTime.new!(@today, ~T[13:00:00], "Etc/UTC")
          },
          overrides
        )
      )
  end

  defp scope, do: LifeTrackerWeb.DataCase.scope_for(LifeTrackerWeb.DataCase.register_user())

  describe "diet goals" do
    test "create_goal/2 with valid data creates a goal" do
      assert {:ok, goal} = DietGoals.create_goal(scope(), goal_attrs())
      assert goal.name == "Calorie cap"
      assert goal.metric == "calories"
      assert goal.active == true
    end

    test "create_goal/2 requires the core fields" do
      assert {:error, changeset} = DietGoals.create_goal(scope(), %{})

      assert errors_on(changeset) |> Map.keys() |> Enum.sort() == [
               :metric,
               :name,
               :period,
               :start_date,
               :target,
               :unit
             ]
    end

    test "create_goal/2 rejects invalid metric, period, and target" do
      s = scope()

      assert {:error, changeset} = DietGoals.create_goal(s, goal_attrs(metric: "steps"))
      assert "is invalid" in errors_on(changeset).metric

      assert {:error, changeset} = DietGoals.create_goal(s, goal_attrs(period: "monthly"))
      assert "is invalid" in errors_on(changeset).period

      assert {:error, changeset} = DietGoals.create_goal(s, goal_attrs(target: 0))
      assert "must be greater than 0" in errors_on(changeset).target
    end

    test "create_goal/2 rejects an end_date on or before start_date" do
      assert {:error, changeset} = DietGoals.create_goal(scope(), goal_attrs(end_date: @today))
      assert "must be after the start date" in errors_on(changeset).end_date
    end

    test "end_date is optional" do
      assert {:ok, goal} = DietGoals.create_goal(scope(), goal_attrs(end_date: nil))
      assert goal.end_date == nil
    end

    test "upsert_goal/2 updates an existing goal by name" do
      s = scope()
      {:ok, goal} = DietGoals.create_goal(s, goal_attrs())

      assert {:ok, updated} = DietGoals.upsert_goal(s, goal_attrs(target: 1_800.0))
      assert updated.id == goal.id
      assert updated.target == 1_800.0
      assert DietGoals.list_goals(s) |> length() == 1
    end

    test "upsert_goal/2 creates a goal when the name is new" do
      assert {:ok, goal} = DietGoals.upsert_goal(scope(), goal_attrs(name: "Protein floor"))
      assert goal.name == "Protein floor"
    end

    test "delete_goal/2 removes the goal" do
      s = scope()
      {:ok, goal} = DietGoals.create_goal(s, goal_attrs())

      assert {:ok, _} = DietGoals.delete_goal(s, goal)
      assert DietGoals.list_goals(s) == []
    end

    test "change_goal/2 returns a changeset" do
      {:ok, goal} = DietGoals.create_goal(scope(), goal_attrs())
      assert %Ecto.Changeset{} = DietGoals.change_goal(goal, %{target: 1_500.0})
    end
  end

  describe "list_goals/2" do
    test "filters by active" do
      s = scope()
      {:ok, _} = DietGoals.create_goal(s, goal_attrs())
      {:ok, _} = DietGoals.create_goal(s, goal_attrs(name: "Paused", active: false))

      assert [%{name: "Calorie cap"}] = DietGoals.list_goals(s, active: true)
      assert [%{name: "Paused"}] = DietGoals.list_goals(s, active: false)
      assert length(DietGoals.list_goals(s)) == 2
    end

    test "orders by name" do
      s = scope()
      {:ok, _} = DietGoals.create_goal(s, goal_attrs(name: "Zinc target"))
      {:ok, _} = DietGoals.create_goal(s, goal_attrs(name: "Alpha target"))

      assert Enum.map(DietGoals.list_goals(s), & &1.name) == ["Alpha target", "Zinc target"]
    end
  end

  describe "window_for/2" do
    test "daily goals use the same day" do
      assert DietGoals.window_for(%Goal{period: "daily"}, @today) == {@today, @today}
    end

    test "weekly goals span the full ISO week" do
      {start, stop} = DietGoals.window_for(%Goal{period: "weekly"}, @today)
      assert Calendar.strftime(start, "%u") == "1"
      assert Calendar.strftime(stop, "%u") == "7"
      assert Date.diff(stop, start) == 6
    end
  end

  describe "progress/3" do
    test "sums the goal metric over the window" do
      s = scope()
      {:ok, goal} = DietGoals.create_goal(s, goal_attrs(target: 1_000.0))
      meal(s, %{name: "Big lunch", calories: 600})

      meal(s, %{
        name: "Old meal",
        calories: 900,
        eaten_at: DateTime.new!(Date.add(@today, -10), ~T[11:00:00], "Etc/UTC")
      })

      progress = DietGoals.progress(s, goal, @today)
      assert progress.total == 600.0
      assert progress.target == 1_000.0
      assert progress.percent == 60.0
      assert progress.window == {@today, @today}
      assert progress.goal.id == goal.id
    end

    test "caps the percentage at 100" do
      s = scope()
      {:ok, goal} = DietGoals.create_goal(s, goal_attrs(target: 500.0))
      meal(s, %{calories: 900})

      assert DietGoals.progress(s, goal, @today).percent == 100.0
    end

    test "protein goals sum protein grams" do
      s = scope()

      {:ok, goal} =
        DietGoals.create_goal(
          s,
          goal_attrs(name: "Protein floor", metric: "protein", target: 40.0, unit: "g")
        )

      meal(s, %{name: "Chicken bowl", food: "chicken", protein_g: 35.0, calories: 0})

      assert DietGoals.progress(s, goal, @today).total == 35.0
    end

    test "reports 0 when no meals fall in the window" do
      s = scope()
      {:ok, goal} = DietGoals.create_goal(s, goal_attrs())

      assert DietGoals.progress(s, goal, Date.add(@today, 20)).total == 0.0
    end
  end

  describe "tenancy" do
    test "another user's goals never appear in lists or aggregates" do
      s = scope()
      other = scope()

      {:ok, mine} = DietGoals.create_goal(s, goal_attrs(name: "Mine"))
      {:ok, theirs} = DietGoals.create_goal(other, goal_attrs(name: "Theirs"))
      meal(other, %{calories: 4_999})

      assert DietGoals.list_goals(s) == [mine]
      assert DietGoals.list_goals(other) |> Enum.map(& &1.id) == [theirs.id]
      assert DietGoals.progress(s, mine, @today).total == 0.0
    end

    test "another user's goal cannot be read, updated, or deleted" do
      s = scope()
      other = scope()
      {:ok, theirs} = DietGoals.create_goal(other, goal_attrs())

      assert_raise RuntimeError, "row does not belong to the current user", fn ->
        DietGoals.get_goal!(s, theirs.id)
      end

      assert_raise RuntimeError, "row does not belong to the current user", fn ->
        DietGoals.update_goal(s, theirs, %{target: 1.0})
      end

      assert_raise RuntimeError, "row does not belong to the current user", fn ->
        DietGoals.delete_goal(s, theirs)
      end

      assert DietGoals.get_goal!(other, theirs.id).id == theirs.id
    end
  end

  describe "realtime events" do
    test "create_goal/2 broadcasts a created event" do
      s = scope()
      :ok = Events.subscribe("diet_goals", Scope.user_id(s))

      assert {:ok, goal} = DietGoals.create_goal(s, goal_attrs())
      assert_receive {:changed, "diet_goals", :created, ^goal}
    end
  end
end
