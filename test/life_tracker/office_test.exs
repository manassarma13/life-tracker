defmodule LifeTracker.OfficeTest do
  use LifeTrackerWeb.DataCase, async: true

  alias LifeTracker.Scope
  alias LifeTracker.Events
  alias LifeTracker.Office
  alias LifeTracker.Office.Project

  @today Date.utc_today()

  defp project_attrs(overrides \\ %{}) do
    Map.merge(
      %{
        name: "Billing rewrite",
        description: "Move invoicing to new service",
        status: "todo",
        priority: "high",
        due_date: Date.add(@today, 5),
        hours_logged: 0.0
      },
      Map.new(overrides)
    )
  end

  defp scope do
    LifeTrackerWeb.DataCase.scope_for(LifeTrackerWeb.DataCase.register_user())
  end

  describe "projects" do
    test "create_project/2 with valid data creates a project" do
      assert {:ok, project} = Office.create_project(scope(), project_attrs())
      assert project.name == "Billing rewrite"
      assert project.status == "todo"
      assert project.hours_logged == 0.0
    end

    test "create_project/2 stamps the row with the scope's user" do
      s = scope()
      {:ok, project} = Office.create_project(s, project_attrs())
      assert project.user_id == s.user.id
    end

    test "create_project/2 requires name, status, and priority" do
      assert {:error, changeset} = Office.create_project(scope(), %{})
      assert errors_on(changeset) |> Map.keys() |> Enum.sort() == [:name, :priority, :status]
    end

    test "create_project/2 rejects unknown status and priority" do
      s = scope()

      assert {:error, changeset} = Office.create_project(s, project_attrs(status: "shipped"))
      assert "is invalid" in errors_on(changeset).status

      assert {:error, changeset} = Office.create_project(s, project_attrs(priority: "critical"))
      assert "is invalid" in errors_on(changeset).priority
    end

    test "create_project/2 rejects negative hours" do
      assert {:error, changeset} =
               Office.create_project(scope(), project_attrs(hours_logged: -1.0))

      assert "must be greater than or equal to 0" in errors_on(changeset).hours_logged
    end

    test "update_project/3 updates fields" do
      s = scope()
      {:ok, project} = Office.create_project(s, project_attrs())

      assert {:ok, updated} =
               Office.update_project(s, project, %{description: "Includes tax module"})

      assert updated.description == "Includes tax module"
    end

    test "delete_project/2 removes the project" do
      s = scope()
      {:ok, project} = Office.create_project(s, project_attrs())
      assert {:ok, _} = Office.delete_project(s, project)
      assert Office.list_projects(s) == []
    end

    test "change_project/2 returns a changeset and takes no scope" do
      {:ok, project} = Office.create_project(scope(), project_attrs())
      assert %Ecto.Changeset{} = Office.change_project(project, %{status: "done"})
    end
  end

  describe "list_projects/2" do
    test "filters by status" do
      s = scope()
      {:ok, _} = Office.create_project(s, project_attrs())
      {:ok, _} = Office.create_project(s, project_attrs(name: "Docs pass", status: "done"))

      assert [%{name: "Billing rewrite"}] = Office.list_projects(s, status: "todo")
      assert [%{name: "Docs pass"}] = Office.list_projects(s, status: "done")
      assert length(Office.list_projects(s)) == 2
    end

    test "orders by priority then due date" do
      s = scope()

      {:ok, _} =
        Office.create_project(
          s,
          project_attrs(name: "Low", priority: "low", due_date: Date.add(@today, 1))
        )

      {:ok, _} =
        Office.create_project(
          s,
          project_attrs(name: "High late", priority: "high", due_date: Date.add(@today, 9))
        )

      {:ok, _} =
        Office.create_project(
          s,
          project_attrs(name: "High soon", priority: "high", due_date: Date.add(@today, 2))
        )

      assert Enum.map(Office.list_projects(s), & &1.name) == ["High soon", "High late", "Low"]
    end
  end

  describe "status and hours" do
    test "update_project_status/3 moves a project" do
      s = scope()
      {:ok, project} = Office.create_project(s, project_attrs())
      assert {:ok, updated} = Office.update_project_status(s, project, "in_progress")
      assert updated.status == "in_progress"
    end

    test "update_project_status/3 rejects an unknown status" do
      s = scope()
      {:ok, project} = Office.create_project(s, project_attrs())
      assert {:error, changeset} = Office.update_project_status(s, project, "archived")
      assert "is invalid" in errors_on(changeset).status
    end

    test "log_hours/3 adds to the existing total" do
      s = scope()
      {:ok, project} = Office.create_project(s, project_attrs(hours_logged: 2.5))
      assert {:ok, updated} = Office.log_hours(s, project, 1.5)
      assert updated.hours_logged == 4.0
      assert {:ok, again} = Office.log_hours(s, updated, 1)
      assert again.hours_logged == 5.0
    end

    test "open_projects/1 takes a list and excludes done projects" do
      projects = [%Project{status: "todo"}, %Project{status: "done"}, %Project{status: "blocked"}]
      assert length(Office.open_projects(projects)) == 2
    end
  end

  describe "counts and overdue" do
    test "count_projects/1 and open_count/1 count the scope's rows" do
      s = scope()
      {:ok, _} = Office.create_project(s, project_attrs())
      {:ok, _} = Office.create_project(s, project_attrs(name: "Docs pass", status: "done"))

      assert Office.count_projects(s) == 2
      assert Office.open_count(s) == 1
    end

    test "overdue_projects/2 lists past due open projects, oldest first" do
      s = scope()

      {:ok, older} =
        Office.create_project(s, project_attrs(name: "Late", due_date: Date.add(@today, -3)))

      {:ok, newer} =
        Office.create_project(s, project_attrs(name: "Later", due_date: Date.add(@today, -1)))

      {:ok, _} = Office.create_project(s, project_attrs(name: "Due today", due_date: @today))

      {:ok, _} =
        Office.create_project(
          s,
          project_attrs(name: "Done late", due_date: Date.add(@today, -5), status: "done")
        )

      {:ok, _} = Office.create_project(s, project_attrs(name: "No due date", due_date: nil))

      assert Office.overdue_projects(s, @today) == [older, newer]
    end
  end

  describe "tenancy" do
    test "another user's projects never appear in lists or counts" do
      s = scope()
      other = scope()

      {:ok, mine} = Office.create_project(s, project_attrs())
      {:ok, theirs} = Office.create_project(other, project_attrs(name: "Private plan"))

      assert Office.list_projects(s) == [mine]
      assert Office.list_projects(s, status: "todo") == [mine]
      assert Office.count_projects(s) == 1
      assert Office.open_count(s) == 1
      assert Office.overdue_projects(s, @today) == []

      assert Office.list_projects(other) == [theirs]
      assert Office.count_projects(other) == 1
    end

    test "another user's project raises on get, update, and delete" do
      s = scope()
      other = scope()
      {:ok, theirs} = Office.create_project(other, project_attrs())

      assert_raise Ecto.NoResultsError, fn ->
        Office.get_project!(s, theirs.id)
      end

      assert_raise RuntimeError, "row does not belong to the current user", fn ->
        Office.update_project(s, theirs, %{name: "Hijacked"})
      end

      assert_raise RuntimeError, "row does not belong to the current user", fn ->
        Office.delete_project(s, theirs)
      end

      assert Office.get_project!(other, theirs.id).name == "Billing rewrite"
    end
  end

  describe "realtime" do
    test "create_project/2 broadcasts a created event" do
      s = scope()
      Events.subscribe("projects", Scope.user_id(s))

      {:ok, project} = Office.create_project(s, project_attrs())

      assert_receive {:changed, "projects", :created, ^project}
    end

    test "update_project_status/3 and delete_project/2 broadcast updated and deleted events" do
      s = scope()
      Events.subscribe("projects", Scope.user_id(s))

      {:ok, project} = Office.create_project(s, project_attrs())
      {:ok, updated} = Office.update_project_status(s, project, "done")

      assert_receive {:changed, "projects", :updated, ^updated}

      {:ok, deleted} = Office.delete_project(s, updated)

      assert_receive {:changed, "projects", :deleted, ^deleted}
    end
  end
end
