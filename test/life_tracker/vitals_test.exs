defmodule LifeTracker.VitalsTest do
  use LifeTrackerWeb.DataCase, async: true

  alias LifeTracker.Scope
  alias LifeTracker.Events
  alias LifeTracker.Vitals
  alias LifeTracker.Vitals.Vital

  @today Date.utc_today()

  defp vital_attrs(overrides \\ %{}) do
    Map.merge(
      %{
        metric: "weight",
        value: 72.5,
        unit: "kg",
        taken_at: DateTime.new!(@today, ~T[07:00:00], "Etc/UTC")
      },
      Map.new(overrides)
    )
  end

  defp scope, do: LifeTrackerWeb.DataCase.scope_for(LifeTrackerWeb.DataCase.register_user())

  describe "vitals" do
    test "create_vital/2 with valid data creates a reading" do
      assert {:ok, vital} = Vitals.create_vital(scope(), vital_attrs())
      assert vital.metric == "weight"
      assert vital.value == 72.5
      assert vital.unit == "kg"
    end

    test "create_vital/2 requires metric, value, and taken_at" do
      assert {:error, changeset} = Vitals.create_vital(scope(), %{})
      assert errors_on(changeset) |> Map.keys() |> Enum.sort() == [:metric, :taken_at, :value]
    end

    test "create_vital/2 rejects unknown metrics and out-of-range values" do
      s = scope()

      assert {:error, changeset} = Vitals.create_vital(s, vital_attrs(metric: "glucose"))
      assert "is invalid" in errors_on(changeset).metric

      assert {:error, changeset} = Vitals.create_vital(s, vital_attrs(value: -1))
      assert "must be greater than or equal to 0" in errors_on(changeset).value
    end

    test "update_vital/3 and delete_vital/2" do
      s = scope()
      {:ok, vital} = Vitals.create_vital(s, vital_attrs())

      assert {:ok, updated} = Vitals.update_vital(s, vital, %{value: 71.8})
      assert updated.value == 71.8
      assert {:ok, _} = Vitals.delete_vital(s, updated)
      assert Vitals.list_vitals(s) == []
    end

    test "change_vital/2 returns a changeset" do
      {:ok, vital} = Vitals.create_vital(scope(), vital_attrs())
      assert %Ecto.Changeset{} = Vitals.change_vital(vital, %{value: 70.0})
    end
  end

  describe "list_vitals/2" do
    test "filters by metric and respects the limit" do
      s = scope()
      {:ok, _} = Vitals.create_vital(s, vital_attrs())

      {:ok, _} =
        Vitals.create_vital(s, vital_attrs(metric: "resting_hr", value: 58.0, unit: "bpm"))

      assert [%{metric: "weight"}] = Vitals.list_vitals(s, metric: "weight")
      assert [%{metric: "resting_hr"}] = Vitals.list_vitals(s, metric: "resting_hr")
      assert length(Vitals.list_vitals(s, limit: 1)) == 1
    end

    test "orders newest first" do
      s = scope()

      {:ok, _} =
        Vitals.create_vital(
          s,
          vital_attrs(taken_at: DateTime.new!(@today, ~T[06:00:00], "Etc/UTC"))
        )

      {:ok, _} =
        Vitals.create_vital(
          s,
          vital_attrs(taken_at: DateTime.new!(@today, ~T[22:00:00], "Etc/UTC"))
        )

      assert Enum.map(Vitals.list_vitals(s), & &1.taken_at.hour) == [22, 6]
    end
  end

  describe "latest_reading/3" do
    test "returns the newest reading for the given day" do
      s = scope()

      {:ok, _} =
        Vitals.create_vital(
          s,
          vital_attrs(value: 72.0, taken_at: DateTime.new!(@today, ~T[07:00:00], "Etc/UTC"))
        )

      {:ok, _} =
        Vitals.create_vital(
          s,
          vital_attrs(value: 71.5, taken_at: DateTime.new!(@today, ~T[19:00:00], "Etc/UTC"))
        )

      {:ok, _} =
        Vitals.create_vital(
          s,
          vital_attrs(
            value: 73.0,
            taken_at: DateTime.new!(Date.add(@today, -1), ~T[12:00:00], "Etc/UTC")
          )
        )

      assert Vitals.latest_reading(s, "weight", @today).value == 71.5
      assert Vitals.latest_reading(s, "weight", Date.add(@today, -1)).value == 73.0
    end

    test "returns nil when there is no reading that day" do
      assert Vitals.latest_reading(scope(), "sleep_hours", @today) == nil
    end
  end

  describe "series/3" do
    test "returns readings ascending within the window" do
      s = scope()

      {:ok, _} =
        Vitals.create_vital(
          s,
          vital_attrs(
            metric: "steps",
            value: 8_000.0,
            taken_at: DateTime.new!(@today, ~T[23:00:00], "Etc/UTC")
          )
        )

      {:ok, _} =
        Vitals.create_vital(
          s,
          vital_attrs(
            metric: "steps",
            value: 6_000.0,
            taken_at: DateTime.new!(@today, ~T[09:00:00], "Etc/UTC")
          )
        )

      {:ok, _} =
        Vitals.create_vital(
          s,
          vital_attrs(
            metric: "steps",
            value: 9_999.0,
            taken_at: DateTime.new!(Date.add(@today, -30), ~T[12:00:00], "Etc/UTC")
          )
        )

      assert Enum.map(Vitals.series(s, "steps", 14), & &1.value) == [6_000.0, 8_000.0]
    end
  end

  describe "average/3" do
    test "averages readings inside the window only" do
      s = scope()
      {:ok, _} = Vitals.create_vital(s, vital_attrs(metric: "steps", value: 4_000.0))

      {:ok, _} =
        Vitals.create_vital(
          s,
          vital_attrs(
            metric: "steps",
            value: 8_000.0,
            taken_at: DateTime.new!(@today, ~T[12:00:00], "Etc/UTC")
          )
        )

      {:ok, _} =
        Vitals.create_vital(
          s,
          vital_attrs(
            metric: "steps",
            value: 99_000.0,
            taken_at: DateTime.new!(Date.add(@today, -30), ~T[12:00:00], "Etc/UTC")
          )
        )

      assert Vitals.average(s, "steps", 14) == 6_000.0
      assert Vitals.average(s, "resting_hr", 14) == nil
    end
  end

  describe "tenancy" do
    test "another user's readings never appear in lists or aggregates" do
      s = scope()
      other = scope()
      {:ok, mine} = Vitals.create_vital(s, vital_attrs(value: 70.0))
      {:ok, theirs} = Vitals.create_vital(other, vital_attrs(value: 120.0))

      assert Vitals.list_vitals(s) == [mine]
      assert Vitals.series(s, "weight", 14) |> Enum.map(& &1.value) == [70.0]
      assert Vitals.average(s, "weight", 14) == 70.0
      assert Vitals.latest_reading(s, "weight", @today).value == 70.0
      assert Vitals.list_vitals(other) |> Enum.map(& &1.id) == [theirs.id]
    end

    test "another user's vital cannot be read, updated, or deleted" do
      s = scope()
      other = scope()
      {:ok, theirs} = Vitals.create_vital(other, vital_attrs())

      assert_raise RuntimeError, "row does not belong to the current user", fn ->
        Vitals.get_vital!(s, theirs.id)
      end

      assert_raise RuntimeError, "row does not belong to the current user", fn ->
        Vitals.update_vital(s, theirs, %{value: 1.0})
      end

      assert_raise RuntimeError, "row does not belong to the current user", fn ->
        Vitals.delete_vital(s, theirs)
      end

      assert Vitals.get_vital!(other, theirs.id).id == theirs.id
    end
  end

  describe "realtime events" do
    test "create_vital/2 broadcasts a created event" do
      s = scope()
      :ok = Events.subscribe("vitals", Scope.user_id(s))

      assert {:ok, vital} = Vitals.create_vital(s, vital_attrs())
      assert_receive {:changed, "vitals", :created, ^vital}
    end
  end

  describe "default_unit/1" do
    test "maps known metrics to units" do
      assert Vital.default_unit("weight") == "kg"
      assert Vital.default_unit("resting_hr") == "bpm"
      assert Vital.default_unit("sleep_hours") == "h"
      assert Vital.default_unit("steps") == "steps"
      assert Vital.default_unit("body_fat") == "%"
      assert Vital.default_unit("systolic") == "mmHg"
      assert Vital.default_unit("diastolic") == "mmHg"
      assert Vital.default_unit("mood") == "1-5"
      assert Vital.default_unit("unknown") == ""
    end
  end
end
