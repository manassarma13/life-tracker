defmodule LifeTracker.WorkoutsTest do
  use LifeTrackerWeb.DataCase, async: true

  alias LifeTracker.Scope
  alias LifeTracker.Events
  alias LifeTracker.Workouts
  alias LifeTracker.Workouts.Workout

  @today Date.utc_today()

  defp workout_attrs(overrides \\ %{}) do
    Map.merge(
      %{
        name: "Push day",
        discipline: "strength",
        duration_min: 45,
        intensity: "moderate",
        calories_burned: 320,
        muscle_group: "chest",
        workout_at: DateTime.new!(@today, ~T[07:30:00], "Etc/UTC")
      },
      Map.new(overrides)
    )
  end

  describe "create_workout/2" do
    test "with valid data creates a workout owned by the scope's user" do
      scope = LifeTrackerWeb.DataCase.scope_for(LifeTrackerWeb.DataCase.register_user())

      assert {:ok, workout} = Workouts.create_workout(scope, workout_attrs())
      assert workout.name == "Push day"
      assert workout.discipline == "strength"
      assert workout.duration_min == 45
      assert workout.user_id == scope.user.id
    end

    test "requires name, discipline, duration, intensity, and time" do
      scope = LifeTrackerWeb.DataCase.scope_for(LifeTrackerWeb.DataCase.register_user())

      assert {:error, changeset} = Workouts.create_workout(scope, %{})

      assert errors_on(changeset) |> Map.keys() |> Enum.sort() == [
               :discipline,
               :duration_min,
               :intensity,
               :name,
               :workout_at
             ]
    end

    test "rejects unknown discipline and intensity" do
      scope = LifeTrackerWeb.DataCase.scope_for(LifeTrackerWeb.DataCase.register_user())

      assert {:error, changeset} =
               Workouts.create_workout(scope, workout_attrs(discipline: "parkour"))

      assert "is invalid" in errors_on(changeset).discipline

      assert {:error, changeset} =
               Workouts.create_workout(scope, workout_attrs(intensity: "extreme"))

      assert "is invalid" in errors_on(changeset).intensity
    end

    test "rejects out-of-range durations" do
      scope = LifeTrackerWeb.DataCase.scope_for(LifeTrackerWeb.DataCase.register_user())

      assert {:error, changeset} = Workouts.create_workout(scope, workout_attrs(duration_min: 0))
      assert "must be greater than 0" in errors_on(changeset).duration_min

      assert {:error, changeset} =
               Workouts.create_workout(scope, workout_attrs(duration_min: 600))

      assert "must be less than 600" in errors_on(changeset).duration_min
    end
  end

  describe "update_workout/3 and delete_workout/2" do
    test "update_workout/3 updates fields" do
      scope = LifeTrackerWeb.DataCase.scope_for(LifeTrackerWeb.DataCase.register_user())
      {:ok, workout} = Workouts.create_workout(scope, workout_attrs())

      assert {:ok, updated} =
               Workouts.update_workout(scope, workout, %{duration_min: 60, notes: "PR on bench"})

      assert updated.duration_min == 60
      assert updated.notes == "PR on bench"
    end

    test "delete_workout/2 removes the workout" do
      scope = LifeTrackerWeb.DataCase.scope_for(LifeTrackerWeb.DataCase.register_user())
      {:ok, workout} = Workouts.create_workout(scope, workout_attrs())

      assert {:ok, _} = Workouts.delete_workout(scope, workout)
      assert Workouts.list_workouts(scope) == []
    end
  end

  describe "get_workout!/2" do
    test "returns the workout owned by the scope" do
      scope = LifeTrackerWeb.DataCase.scope_for(LifeTrackerWeb.DataCase.register_user())
      {:ok, workout} = Workouts.create_workout(scope, workout_attrs())

      assert Workouts.get_workout!(scope, workout.id).id == workout.id
    end

    test "raises for a missing id" do
      scope = LifeTrackerWeb.DataCase.scope_for(LifeTrackerWeb.DataCase.register_user())

      assert_raise Ecto.NoResultsError, fn -> Workouts.get_workout!(scope, -1) end
    end
  end

  describe "change_workout/2" do
    test "returns a changeset" do
      scope = LifeTrackerWeb.DataCase.scope_for(LifeTrackerWeb.DataCase.register_user())
      {:ok, workout} = Workouts.create_workout(scope, workout_attrs())

      assert %Ecto.Changeset{} = Workouts.change_workout(workout, %{duration_min: 30})
    end
  end

  describe "list_workouts/2" do
    test "filters by date and discipline" do
      scope = LifeTrackerWeb.DataCase.scope_for(LifeTrackerWeb.DataCase.register_user())
      yesterday = Date.add(@today, -1)

      {:ok, _} = Workouts.create_workout(scope, workout_attrs())

      {:ok, _} =
        Workouts.create_workout(
          scope,
          workout_attrs(
            name: "Swim",
            discipline: "swimming",
            workout_at: DateTime.new!(yesterday, ~T[18:00:00], "Etc/UTC")
          )
        )

      assert [%{name: "Push day"}] = Workouts.list_workouts(scope, date: @today)
      assert [%{name: "Swim"}] = Workouts.list_workouts(scope, date: yesterday)
      assert [%{discipline: "swimming"}] = Workouts.list_workouts(scope, discipline: "swimming")
      assert Workouts.list_workouts(scope, date: @today, discipline: "swimming") == []
    end

    test "orders newest first and honours :limit" do
      scope = LifeTrackerWeb.DataCase.scope_for(LifeTrackerWeb.DataCase.register_user())

      {:ok, _} =
        Workouts.create_workout(
          scope,
          workout_attrs(
            name: "Morning",
            workout_at: DateTime.new!(@today, ~T[06:00:00], "Etc/UTC")
          )
        )

      {:ok, _} =
        Workouts.create_workout(
          scope,
          workout_attrs(
            name: "Evening",
            workout_at: DateTime.new!(@today, ~T[20:00:00], "Etc/UTC")
          )
        )

      assert Enum.map(Workouts.list_workouts(scope, date: @today), & &1.name) == [
               "Evening",
               "Morning"
             ]

      assert Enum.map(Workouts.list_workouts(scope, date: @today, limit: 1), & &1.name) == [
               "Evening"
             ]
    end
  end

  describe "minutes" do
    test "total_minutes/1 sums a list of workouts" do
      workouts = [%Workout{duration_min: 30}, %Workout{duration_min: 45}]
      assert Workouts.total_minutes(workouts) == 75
      assert Workouts.total_minutes([]) == 0
    end

    test "weekly_minutes/2 counts only the current ISO week" do
      scope = LifeTrackerWeb.DataCase.scope_for(LifeTrackerWeb.DataCase.register_user())

      {:ok, _} = Workouts.create_workout(scope, workout_attrs())

      {:ok, _} =
        Workouts.create_workout(
          scope,
          workout_attrs(
            name: "Last week",
            workout_at: DateTime.new!(Date.add(@today, -14), ~T[07:00:00], "Etc/UTC")
          )
        )

      assert Workouts.weekly_minutes(scope, @today) == 45
      assert Workouts.weekly_minutes(scope) == 45
    end

    test "week_dates/1 returns Monday..Sunday" do
      {start, stop} = Workouts.week_dates(Date.add(@today, 3))
      assert Calendar.strftime(start, "%u") == "1"
      assert Calendar.strftime(stop, "%u") == "7"
      assert Date.diff(stop, start) == 6
    end

    test "day_stats/2 counts sessions and minutes in SQL" do
      scope = LifeTrackerWeb.DataCase.scope_for(LifeTrackerWeb.DataCase.register_user())

      {:ok, _} = Workouts.create_workout(scope, workout_attrs())

      {:ok, _} =
        Workouts.create_workout(
          scope,
          workout_attrs(name: "Yoga", discipline: "yoga", duration_min: 20)
        )

      assert Workouts.day_stats(scope, @today) == %{count: 2, minutes: 65}
      assert Workouts.day_stats(scope, Date.add(@today, -9)) == %{count: 0, minutes: 0}
    end
  end

  describe "tenancy" do
    test "lists and aggregates only the scope's rows" do
      scope = LifeTrackerWeb.DataCase.scope_for(LifeTrackerWeb.DataCase.register_user())
      other_scope = LifeTrackerWeb.DataCase.scope_for(LifeTrackerWeb.DataCase.register_user())

      {:ok, mine} = Workouts.create_workout(scope, workout_attrs())

      {:ok, theirs} =
        Workouts.create_workout(
          other_scope,
          workout_attrs(name: "Someone else", duration_min: 300)
        )

      assert Workouts.list_workouts(scope) == [mine]
      assert Workouts.list_workouts(scope, date: @today) == [mine]
      assert Workouts.total_minutes(Workouts.list_workouts(scope)) == 45
      assert Workouts.weekly_minutes(scope, @today) == 45
      assert Workouts.day_stats(scope, @today) == %{count: 1, minutes: 45}
      assert Workouts.list_workouts(other_scope) == [theirs]
    end

    test "get_workout!/2, update_workout/3, and delete_workout/2 reject another user's row" do
      scope = LifeTrackerWeb.DataCase.scope_for(LifeTrackerWeb.DataCase.register_user())
      other_scope = LifeTrackerWeb.DataCase.scope_for(LifeTrackerWeb.DataCase.register_user())
      {:ok, theirs} = Workouts.create_workout(other_scope, workout_attrs())

      assert_raise RuntimeError, "row does not belong to the current user", fn ->
        Workouts.get_workout!(scope, theirs.id)
      end

      assert_raise RuntimeError, "row does not belong to the current user", fn ->
        Workouts.update_workout(scope, theirs, %{duration_min: 1})
      end

      assert_raise RuntimeError, "row does not belong to the current user", fn ->
        Workouts.delete_workout(scope, theirs)
      end

      assert Workouts.get_workout!(other_scope, theirs.id).id == theirs.id
    end
  end

  describe "realtime events" do
    test "create/update/delete broadcast {:changed, \"workouts\", action, workout}" do
      scope = LifeTrackerWeb.DataCase.scope_for(LifeTrackerWeb.DataCase.register_user())
      :ok = Events.subscribe("workouts", Scope.user_id(scope))

      {:ok, workout} = Workouts.create_workout(scope, workout_attrs())
      assert_receive {:changed, "workouts", :created, ^workout}

      {:ok, updated} = Workouts.update_workout(scope, workout, %{duration_min: 60})
      assert_receive {:changed, "workouts", :updated, ^updated}

      {:ok, deleted} = Workouts.delete_workout(scope, updated)
      assert_receive {:changed, "workouts", :deleted, ^deleted}
    end
  end
end
