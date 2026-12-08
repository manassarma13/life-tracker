defmodule LifeTracker.ChoresTest do
  use LifeTrackerWeb.DataCase, async: true

  alias LifeTracker.Scope
  alias LifeTracker.Chores
  alias LifeTracker.Chores.Chore
  alias LifeTracker.Events
  alias LifeTrackerWeb.DataCase

  @now DateTime.utc_now() |> DateTime.truncate(:second)

  defp chore_attrs(scope, overrides \\ %{}) do
    Map.merge(
      %{
        title: "Kitchen deep clean",
        area: "kitchen",
        frequency: "weekly",
        duration_min: 25,
        recurring: true,
        status: "pending",
        due_at: DateTime.add(@now, 3600, :second)
      },
      Map.new(overrides)
    )
    |> then(&Chores.create_chore(scope, &1))
  end

  describe "chores" do
    test "create_chore/2 with valid data creates a chore owned by the user" do
      scope = DataCase.scope_for(DataCase.register_user())

      assert {:ok, chore} = chore_attrs(scope)
      assert chore.title == "Kitchen deep clean"
      assert chore.area == "kitchen"
      assert chore.status == "pending"
      assert chore.recurring == true
      assert chore.user_id == scope.user.id
    end

    test "create_chore/2 defaults duration and status" do
      scope = DataCase.scope_for(DataCase.register_user())

      {:ok, chore} =
        Chores.create_chore(scope, %{title: "Water plants", frequency: "daily"})

      assert chore.duration_min == 15
      assert chore.status == "pending"
      assert chore.recurring == true
    end

    test "create_chore/2 requires title and frequency" do
      scope = DataCase.scope_for(DataCase.register_user())

      assert {:error, changeset} = Chores.create_chore(scope, %{})
      assert errors_on(changeset) |> Map.keys() |> Enum.sort() == [:frequency, :title]
    end

    test "create_chore/2 rejects unknown frequency and status" do
      scope = DataCase.scope_for(DataCase.register_user())

      assert {:error, changeset} = chore_attrs(scope, frequency: "fortnightly")
      assert "is invalid" in errors_on(changeset).frequency

      assert {:error, changeset} = chore_attrs(scope, status: "skipped")
      assert "is invalid" in errors_on(changeset).status
    end

    test "update_chore/3 and delete_chore/2" do
      scope = DataCase.scope_for(DataCase.register_user())
      {:ok, chore} = chore_attrs(scope)

      assert {:ok, updated} = Chores.update_chore(scope, chore, %{area: "balcony"})
      assert updated.area == "balcony"
      assert {:ok, _} = Chores.delete_chore(scope, updated)
      assert Chores.list_chores(scope) == []
    end

    test "change_chore/2 returns a changeset" do
      scope = DataCase.scope_for(DataCase.register_user())
      {:ok, chore} = chore_attrs(scope)

      assert %Ecto.Changeset{} = Chores.change_chore(chore, %{duration_min: 10})
    end
  end

  describe "complete_chore/3" do
    test "marks a recurring chore done and schedules the next due time" do
      scope = DataCase.scope_for(DataCase.register_user())
      {:ok, chore} = chore_attrs(scope)

      assert {:ok, done} = Chores.complete_chore(scope, chore, @now)
      assert done.status == "done"
      assert done.last_done_at == @now
      assert DateTime.compare(done.due_at, @now) == :gt
      assert DateTime.diff(done.due_at, @now) == 7 * 24 * 3600
    end

    test "a non-recurring chore has no next due time" do
      scope = DataCase.scope_for(DataCase.register_user())
      {:ok, chore} = chore_attrs(scope, recurring: false)

      assert {:ok, done} = Chores.complete_chore(scope, chore, @now)
      assert done.status == "done"
      assert done.due_at == nil
    end

    test "as_needed chores clear the due time" do
      scope = DataCase.scope_for(DataCase.register_user())
      {:ok, chore} = chore_attrs(scope, frequency: "as_needed")

      assert {:ok, done} = Chores.complete_chore(scope, chore, @now)
      assert done.due_at == nil
    end
  end

  describe "reopen_chore/3" do
    test "sets the chore pending with a fresh due time" do
      scope = DataCase.scope_for(DataCase.register_user())
      {:ok, chore} = chore_attrs(scope)
      {:ok, done} = Chores.complete_chore(scope, chore, @now)

      assert {:ok, reopened} = Chores.reopen_chore(scope, done, @now)
      assert reopened.status == "pending"
      assert DateTime.diff(reopened.due_at, @now) == 7 * 24 * 3600
    end
  end

  describe "next_due/2" do
    test "advances by the frequency interval" do
      assert DateTime.diff(Chore.next_due(@now, "daily"), @now) == 24 * 3600
      assert DateTime.diff(Chore.next_due(@now, "weekly"), @now) == 7 * 24 * 3600
      assert DateTime.diff(Chore.next_due(@now, "monthly"), @now) == 30 * 24 * 3600
      assert Chore.next_due(@now, "as_needed") == nil
    end
  end

  describe "list_chores/2" do
    test "filters by area and status" do
      scope = DataCase.scope_for(DataCase.register_user())
      {:ok, _} = chore_attrs(scope)
      {:ok, _} = chore_attrs(scope, title: "Laundry", area: "bedroom")
      {:ok, done} = chore_attrs(scope, title: "Trash out", area: "balcony", status: "done")

      assert [%{title: "Kitchen deep clean"}] = Chores.list_chores(scope, area: "kitchen")
      assert [%{title: "Laundry"}] = Chores.list_chores(scope, area: "bedroom")
      assert [%{title: "Trash out"}] = Chores.list_chores(scope, status: "done")
      assert length(Chores.list_chores(scope)) == 3
      assert done.status == "done"
    end

    test "orders by due time then title" do
      scope = DataCase.scope_for(DataCase.register_user())
      {:ok, _} = chore_attrs(scope, title: "Later", due_at: DateTime.add(@now, 7200, :second))
      {:ok, _} = chore_attrs(scope, title: "Sooner", due_at: DateTime.add(@now, 600, :second))

      assert Enum.map(Chores.list_chores(scope), & &1.title) == ["Sooner", "Later"]
    end

    test "areas/1 returns distinct sorted areas" do
      scope = DataCase.scope_for(DataCase.register_user())
      {:ok, _} = chore_attrs(scope, area: "kitchen")
      {:ok, _} = chore_attrs(scope, title: "Second", area: "bedroom")
      {:ok, _} = chore_attrs(scope, title: "Third", area: "kitchen")

      assert Chores.areas(scope) == ["bedroom", "kitchen"]
    end
  end

  describe "overdue?/1 and overdue_chores/1" do
    test "a past due time on a pending chore is overdue" do
      assert Chore.overdue?(%Chore{status: "pending", due_at: DateTime.add(@now, -600, :second)}) ==
               true

      assert Chore.overdue?(%Chore{status: "done", due_at: DateTime.add(@now, -600, :second)}) ==
               false

      assert Chore.overdue?(%Chore{status: "pending", due_at: nil}) == false
    end

    test "overdue_chores/1 filters the list" do
      chores = [
        %Chore{status: "pending", due_at: DateTime.add(@now, -600, :second)},
        %Chore{status: "pending", due_at: DateTime.add(@now, 600, :second)},
        %Chore{status: "done", due_at: DateTime.add(@now, -600, :second)}
      ]

      assert [%{status: "pending"}] = Chores.overdue_chores(chores)
    end

    test "overdue_count/2 counts overdue pending chores in SQL" do
      scope = DataCase.scope_for(DataCase.register_user())
      {:ok, _} = chore_attrs(scope, title: "Late", due_at: DateTime.add(@now, -600, :second))
      {:ok, _} = chore_attrs(scope, title: "On time", due_at: DateTime.add(@now, 600, :second))

      {:ok, _} =
        chore_attrs(scope,
          title: "Late but done",
          status: "done",
          due_at: DateTime.add(@now, -600, :second)
        )

      assert Chores.overdue_count(scope, @now) == 1
    end
  end

  describe "pending_count/1 and pending_minutes/1" do
    test "count and sum only pending chores for the current user" do
      scope = DataCase.scope_for(DataCase.register_user())
      {:ok, _} = chore_attrs(scope, duration_min: 20)
      {:ok, _} = chore_attrs(scope, title: "Second", duration_min: 15)
      {:ok, _} = chore_attrs(scope, title: "Done", duration_min: 40, status: "done")

      assert Chores.pending_count(scope) == 2
      assert Chores.pending_minutes(scope) == 35
    end

    test "empty scope returns zero" do
      scope = DataCase.scope_for(DataCase.register_user())

      assert Chores.pending_count(scope) == 0
      assert Chores.pending_minutes(scope) == 0
    end
  end

  describe "tenancy" do
    test "another user's chores are invisible and unreachable" do
      scope = DataCase.scope_for(DataCase.register_user())
      other_scope = DataCase.scope_for(DataCase.register_user())

      {:ok, mine} = chore_attrs(scope, title: "Mine", duration_min: 20)
      {:ok, theirs} = chore_attrs(other_scope, title: "Theirs", duration_min: 60)

      assert Enum.map(Chores.list_chores(scope), & &1.title) == ["Mine"]
      assert Chores.pending_minutes(scope) == 20
      assert Chores.pending_minutes(other_scope) == 60
      assert Chores.areas(scope) == ["kitchen"]

      assert_raise Ecto.NoResultsError, fn ->
        Chores.get_chore!(scope, theirs.id)
      end

      assert_raise RuntimeError, "row does not belong to the current user", fn ->
        Chores.complete_chore(scope, theirs, @now)
      end

      assert_raise RuntimeError, "row does not belong to the current user", fn ->
        Chores.delete_chore(scope, theirs)
      end

      assert Chores.get_chore!(scope, mine.id).title == "Mine"
      assert Chores.get_chore!(other_scope, theirs.id).title == "Theirs"
    end
  end

  describe "realtime" do
    test "create, complete, and delete broadcast chore changes" do
      scope = DataCase.scope_for(DataCase.register_user())
      Events.subscribe("chores", Scope.user_id(scope))

      {:ok, chore} = chore_attrs(scope)
      assert_receive {:changed, "chores", :created, %{id: id}}

      {:ok, done} = Chores.complete_chore(scope, chore, @now)
      assert_receive {:changed, "chores", :updated, %{id: ^id, status: "done"}}

      {:ok, _} = Chores.delete_chore(scope, done)
      assert_receive {:changed, "chores", :deleted, %{id: ^id}}
    end
  end
end
