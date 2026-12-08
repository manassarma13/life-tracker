defmodule LifeTrackerWeb.OfficeLiveTest do
  use LifeTrackerWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  alias LifeTracker.Office
  alias LifeTracker.Office.Project

  @today Date.utc_today()

  setup %{conn: conn} do
    user = LifeTrackerWeb.DataCase.register_user()
    %{conn: log_in_user(conn, user), user: user, scope: LifeTrackerWeb.DataCase.scope_for(user)}
  end

  defp attrs(name, overrides) do
    Map.merge(
      %{name: name, status: "todo", priority: "medium", hours_logged: 0.0},
      overrides
    )
  end

  defp create(scope, name, overrides \\ %{}) do
    {:ok, project} = Office.create_project(scope, attrs(name, overrides))
    project
  end

  defp stat(view, label) do
    html = view |> element(~s(.lt-stat[data-label="#{label}"] .lt-stat__value)) |> render()
    [_, value] = Regex.run(~r{<strong[^>]*>(.*?)</strong>}, html)
    value
  end

  defp item?(view, name) do
    has_element?(view, "#project-items .lt-card__title", name)
  end

  # The title element only holds the name; status, priority, hours, and the
  # overdue badge live in the card body, so assert against the whole card.
  defp item_title(view, name) do
    view |> element("#project-items .lt-card", name) |> render()
  end

  defp open_editor(view) do
    _html = view |> element(~s(button[phx-click="new"])) |> render_click()
    view
  end

  test "renders the page with its key elements", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/office")

    assert has_element?(view, "#project-filters")
    assert has_element?(view, "#project-items")
    assert has_element?(view, ~s(button[phx-click="new"]))
    assert stat(view, "Projects") == "0"
    assert stat(view, "Open") == "0"
    assert has_element?(view, ".lt-empty-state")
    refute has_element?(view, "#project-editor")
    refute has_element?(view, "#project-form")
  end

  test "creates a project through the form", %{conn: conn, scope: scope} do
    {:ok, view, _html} = live(conn, ~p"/office")

    view = open_editor(view)
    assert has_element?(view, "#project-editor")
    assert has_element?(view, "#project-form")

    html =
      view
      |> form("#project-form",
        project: %{
          name: "Billing rewrite",
          status: "in_progress",
          priority: "high",
          due_date: Date.add(@today, 5),
          hours_logged: "2.5",
          description: "Move invoicing to the new API"
        }
      )
      |> render_submit()

    assert html =~ "Project created"
    assert item_title(view, "Billing rewrite") =~ "Billing rewrite"
    assert item_title(view, "Billing rewrite") =~ "2.5h"
    assert stat(view, "Projects") == "1"
    assert stat(view, "Open") == "1"
    assert stat(view, "Hours") == "2.5"
    refute has_element?(view, "#project-editor")

    assert %Project{name: "Billing rewrite", status: "in_progress", priority: "high"} =
             Office.list_projects(scope) |> hd()
  end

  test "shows validation errors and keeps the editor open", %{conn: conn, scope: scope} do
    {:ok, view, _html} = live(conn, ~p"/office")

    view = open_editor(view)

    html =
      view
      |> form("#project-form", project: %{name: "", status: "todo", priority: "medium"})
      |> render_submit()

    assert html =~ "Could not create project"
    assert has_element?(view, "#project-editor")
    assert view |> element(".lt-field__error") |> render() =~ ~r{can('|&#39;)t be blank}

    changed =
      view
      |> form("#project-form", project: %{name: "Billing rewrite"})
      |> render_change()

    assert changed =~ "Could not create project"
    assert has_element?(view, "#project-editor")
    assert Office.list_projects(scope) == []
  end

  test "rejects an invalid status selection", %{conn: conn, scope: scope} do
    {:ok, view, _html} = live(conn, ~p"/office")

    view = open_editor(view)

    # The status select is rendered from Project.statuses(), so an invalid
    # status cannot be submitted from the UI at all.
    for status <- Project.statuses() do
      assert has_element?(
               view,
               ~s(#project-form select[name="project[status]"] option[value="#{status}"])
             )
    end

    refute has_element?(
             view,
             ~s(#project-form select[name="project[status]"] option[value="archived"])
           )

    # The context still rejects it server-side.
    assert {:error, changeset} =
             Office.create_project(scope, %{
               name: "Odd project",
               status: "archived",
               priority: "low"
             })

    assert Ecto.Changeset.get_field(changeset, :status) == "archived"
    assert Office.list_projects(scope) == []
  end

  test "edits and saves an existing project", %{conn: conn, scope: scope} do
    project = create(scope, "Docs refresh", %{hours_logged: 1.0, priority: "low"})

    {:ok, view, _html} = live(conn, ~p"/office")

    assert stat(view, "Projects") == "1"
    assert stat(view, "Hours") == "1.0"

    _html = view |> element(~s(button[phx-click="edit"])) |> render_click()
    assert has_element?(view, "#project-editor")
    assert has_element?(view, "#project-form")

    html =
      view
      |> form("#project-form",
        project: %{
          name: "Docs refresh",
          status: "done",
          priority: "high",
          due_date: Date.add(@today, 10),
          hours_logged: "4.5",
          description: "Rewritten guide"
        }
      )
      |> render_submit()

    assert html =~ "Project updated"
    assert stat(view, "Hours") == "4.5"
    assert stat(view, "Open") == "0"
    assert item_title(view, "Docs refresh") =~ "High"
    refute has_element?(view, "#project-editor")

    assert %{status: "done", priority: "high", hours_logged: 4.5, description: "Rewritten guide"} =
             Office.get_project!(scope, project.id)
  end

  test "cancel closes the editor without saving", %{conn: conn, scope: scope} do
    {:ok, view, _html} = live(conn, ~p"/office")

    view = open_editor(view)
    assert has_element?(view, "#project-editor")

    html = view |> element(~s(button[phx-click="cancel"])) |> render_click()

    assert html =~ "Office"
    refute has_element?(view, "#project-editor")
    assert Office.list_projects(scope) == []
  end

  test "deletes a project", %{conn: conn, scope: scope} do
    project = create(scope, "Throwaway spike")

    {:ok, view, _html} = live(conn, ~p"/office")

    assert stat(view, "Projects") == "1"

    html = view |> element(~s(button[phx-click="delete"])) |> render_click()

    assert html =~ "Project deleted"
    assert stat(view, "Projects") == "0"
    refute item?(view, "Throwaway spike")
    assert Office.list_projects(scope) == []
    assert_raise Ecto.NoResultsError, fn -> Office.get_project!(scope, project.id) end
  end

  test "sets a project status from the row buttons", %{conn: conn, scope: scope} do
    project = create(scope, "Auth hardening")

    {:ok, view, _html} = live(conn, ~p"/office")

    html = view |> element("#project-items button[phx-value-value=\"done\"]") |> render_click()

    assert html =~ "Status set to done"
    assert stat(view, "Open") == "0"
    assert item_title(view, "Auth hardening") =~ "Done"
    assert %{status: "done"} = Office.get_project!(scope, project.id)
  end

  test "logs hours from the row button", %{conn: conn, scope: scope} do
    project = create(scope, "Support queue", %{hours_logged: 1.5})

    {:ok, view, _html} = live(conn, ~p"/office")

    html = view |> element(~s(button[phx-click="log-hours"])) |> render_click()

    assert html =~ "Hours logged"
    assert stat(view, "Hours") == "2.5"
    assert item_title(view, "Support queue") =~ "2.5h"
    assert %{hours_logged: 2.5} = Office.get_project!(scope, project.id)
  end

  test "filters projects by status", %{conn: conn, scope: scope} do
    create(scope, "Morning task", %{status: "todo"})
    create(scope, "Evening task", %{status: "done"})

    {:ok, view, _html} = live(conn, ~p"/office")

    assert stat(view, "Projects") == "2"
    assert stat(view, "Open") == "1"

    _html = view |> element("#project-filters button", "Done") |> render_click()

    assert item?(view, "Evening task")
    refute item?(view, "Morning task")
    assert stat(view, "Projects") == "1"
    assert stat(view, "Open") == "0"

    _html = view |> element("#project-filters button", "Todo") |> render_click()

    assert item?(view, "Morning task")
    refute item?(view, "Evening task")
    assert stat(view, "Projects") == "1"
    assert stat(view, "Open") == "1"

    _html = view |> element("#project-filters button", "All") |> render_click()

    assert item?(view, "Morning task")
    assert item?(view, "Evening task")
    assert stat(view, "Projects") == "2"
  end

  test "flags overdue projects", %{conn: conn, scope: scope} do
    create(scope, "Late deliverable", %{due_date: Date.add(@today, -1)})
    create(scope, "Finished late", %{due_date: Date.add(@today, -1), status: "done"})

    {:ok, view, _html} = live(conn, ~p"/office")

    assert stat(view, "Overdue") == "1"
    assert item_title(view, "Late deliverable") =~ "Overdue"
    refute item_title(view, "Finished late") =~ "Overdue"
  end

  test "refreshes when another process creates a project", %{conn: conn, scope: scope} do
    {:ok, view, _html} = live(conn, ~p"/office")

    create(scope, "External project")

    _ = :sys.get_state(view.pid)

    assert item_title(view, "External project") =~ "External project"
    assert stat(view, "Projects") == "1"
  end
end
