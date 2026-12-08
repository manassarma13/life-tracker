defmodule LifeTrackerWeb.ChoresLiveTest do
  use LifeTrackerWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  alias LifeTracker.Chores

  setup %{conn: conn} do
    user = LifeTrackerWeb.DataCase.register_user()
    %{conn: log_in_user(conn, user), scope: LifeTrackerWeb.DataCase.scope_for(user)}
  end

  defp due(offset_hours) do
    DateTime.add(DateTime.utc_now(), offset_hours * 3600, :second) |> DateTime.to_iso8601()
  end

  defp create(scope, attrs) do
    {:ok, chore} = Chores.create_chore(scope, attrs)
    chore
  end

  defp stat(view, label, value) do
    assert has_element?(
             view,
             ~s(.lt-stat[data-label="#{label}"] .lt-stat__value),
             to_string(value)
           )
  end

  defp item?(view, title) do
    has_element?(view, "#chore-items .lt-item__title", title)
  end

  defp open_editor(view) do
    view |> element(~s(button[phx-click="new"])) |> render_click()
    view
  end

  test "renders the page with its key elements", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/chores")

    assert has_element?(view, "#chore-filters")
    assert has_element?(view, "#chore-items")
    assert has_element?(view, ~s(button[phx-click="new"]))
    stat(view, "Chores", 0)
    stat(view, "Overdue", 0)
    stat(view, "Pending time", 0)
    assert has_element?(view, ".lt-empty-state")
    refute has_element?(view, "#chore-editor")
  end

  test "creates a chore through the form", %{conn: conn, scope: scope} do
    {:ok, view, _html} = live(conn, ~p"/chores")

    view = open_editor(view)
    assert has_element?(view, "#chore-editor")
    assert has_element?(view, "#chore-form")
    assert has_element?(view, "#chore_recurring[checked]")

    html =
      view
      |> form("#chore-form",
        chore: %{
          title: "Dish rinse",
          area: "kitchen",
          frequency: "daily",
          duration_min: "20",
          status: "pending",
          recurring: "true",
          due_at: due(2)
        }
      )
      |> render_submit()

    assert html =~ "Chore created"
    assert item?(view, "Dish rinse")
    stat(view, "Chores", 1)
    stat(view, "Pending time", 20)
    refute has_element?(view, "#chore-editor")

    assert %Chores.Chore{
             title: "Dish rinse",
             area: "kitchen",
             frequency: "daily",
             duration_min: 20,
             status: "pending",
             recurring: true
           } = Chores.list_chores(scope) |> hd()
  end

  test "shows validation errors and keeps the editor open", %{conn: conn, scope: scope} do
    {:ok, view, _html} = live(conn, ~p"/chores")

    view = open_editor(view)

    html =
      view
      |> form("#chore-form",
        chore: %{
          title: "",
          area: "kitchen",
          frequency: "daily",
          duration_min: "0",
          status: "pending",
          recurring: "true"
        }
      )
      |> render_submit()

    assert html =~ "Could not create chore"
    assert has_element?(view, "#chore-editor")
    assert has_element?(view, ".lt-field__error", "can't be blank")

    changed =
      view
      |> form("#chore-form", chore: %{title: "Dish rinse"})
      |> render_change()

    assert changed =~ "Could not create chore"
    assert has_element?(view, "#chore-editor")
    assert Chores.list_chores(scope) == []
  end

  test "the recurring checkbox round-trips", %{conn: conn, scope: scope} do
    chore =
      create(scope, %{
        title: "Bin takeout",
        area: "garage",
        frequency: "weekly",
        duration_min: 10,
        recurring: true,
        due_at: DateTime.add(DateTime.utc_now(), 3600, :second)
      })

    {:ok, view, _html} = live(conn, ~p"/chores")

    view |> element("#chore-items .lt-item button", "Edit") |> render_click()

    assert has_element?(view, "#chore-editor")
    assert has_element?(view, "#chore_recurring[checked]")

    _html =
      view |> element("#chore-form") |> render_change(%{"chore" => %{"recurring" => "false"}})

    refute has_element?(view, "#chore_recurring[checked]")

    html =
      view |> element("#chore-form") |> render_submit(%{"chore" => %{"recurring" => "false"}})

    assert html =~ "Chore updated"
    assert Chores.get_chore!(scope, chore.id).recurring == false

    view |> element("#chore-items .lt-item button", "Edit") |> render_click()
    refute has_element?(view, "#chore_recurring[checked]")

    html = view |> element("#chore-form") |> render_submit(%{"chore" => %{"recurring" => "true"}})
    assert html =~ "Chore updated"
    assert Chores.get_chore!(scope, chore.id).recurring == true

    view |> element("#chore-items .lt-item button", "Edit") |> render_click()
    assert has_element?(view, "#chore_recurring[checked]")
  end

  test "edits and saves an existing chore", %{conn: conn, scope: scope} do
    chore =
      create(scope, %{
        title: "Floor sweep",
        area: "living",
        frequency: "weekly",
        duration_min: 25,
        status: "pending",
        recurring: true,
        due_at: DateTime.add(DateTime.utc_now(), 3600, :second)
      })

    {:ok, view, _html} = live(conn, ~p"/chores")

    stat(view, "Chores", 1)
    stat(view, "Pending time", 25)

    view |> element("#chore-items .lt-item button", "Edit") |> render_click()
    assert has_element?(view, "#chore-editor")

    html =
      view
      |> form("#chore-form",
        chore: %{
          title: "Floor sweep",
          area: "living",
          frequency: "monthly",
          duration_min: "45",
          status: "pending",
          recurring: "true",
          due_at: due(6)
        }
      )
      |> render_submit()

    assert html =~ "Chore updated"
    stat(view, "Pending time", 45)
    assert item?(view, "Floor sweep")
    refute has_element?(view, "#chore-editor")

    assert %{frequency: "monthly", duration_min: 45} = Chores.get_chore!(scope, chore.id)
  end

  test "cancel closes the editor without saving", %{conn: conn, scope: scope} do
    {:ok, view, _html} = live(conn, ~p"/chores")

    view = open_editor(view)
    assert has_element?(view, "#chore-editor")

    html = view |> element(~s(button[phx-click="cancel"])) |> render_click()

    refute has_element?(view, "#chore-editor")
    refute has_element?(view, "#chore-form")
    assert has_element?(view, "button[phx-click=\"new\"]")
    assert html =~ "New chore"
    assert Chores.list_chores(scope) == []
  end

  test "deletes a chore", %{conn: conn, scope: scope} do
    chore =
      create(scope, %{
        title: "Shelf wipe",
        area: "bathroom",
        frequency: "as_needed",
        duration_min: 12,
        recurring: false
      })

    {:ok, view, _html} = live(conn, ~p"/chores")

    stat(view, "Chores", 1)

    html = view |> element("#chore-items .lt-btn--danger") |> render_click()

    assert html =~ "Chore deleted"
    stat(view, "Chores", 0)
    refute item?(view, "Shelf wipe")
    assert has_element?(view, ".lt-empty-state")
    assert Chores.list_chores(scope) == []
    assert_raise Ecto.NoResultsError, fn -> Chores.get_chore!(scope, chore.id) end
  end

  test "filters by area and status", %{conn: conn, scope: scope} do
    create(scope, %{
      title: "Kitchen counter",
      area: "kitchen",
      frequency: "daily",
      duration_min: 15,
      status: "pending"
    })

    create(scope, %{
      title: "Bathroom mirror",
      area: "bathroom",
      frequency: "weekly",
      duration_min: 8,
      status: "done"
    })

    {:ok, view, _html} = live(conn, ~p"/chores")

    stat(view, "Chores", 2)

    view |> element("#chore-filters button", "Kitchen") |> render_click()

    assert item?(view, "Kitchen counter")
    refute item?(view, "Bathroom mirror")
    stat(view, "Chores", 1)

    view |> element("#chore-filters button", "All areas") |> render_click()

    assert item?(view, "Kitchen counter")
    assert item?(view, "Bathroom mirror")

    view |> element("#chore-filters button", "Done") |> render_click()

    refute item?(view, "Kitchen counter")
    assert item?(view, "Bathroom mirror")
    stat(view, "Chores", 1)

    view |> element("#chore-filters button", "Pending") |> render_click()

    assert item?(view, "Kitchen counter")
    refute item?(view, "Bathroom mirror")

    view |> element("#chore-filters button", "All statuses") |> render_click()

    assert item?(view, "Kitchen counter")
    assert item?(view, "Bathroom mirror")
    stat(view, "Chores", 2)
  end

  test "completes and reopens a chore", %{conn: conn, scope: scope} do
    chore =
      create(scope, %{
        title: "Laundry load",
        area: "bedroom",
        frequency: "daily",
        duration_min: 30,
        status: "pending",
        recurring: true,
        due_at: DateTime.add(DateTime.utc_now(), -3600, :second)
      })

    {:ok, view, _html} = live(conn, ~p"/chores")

    stat(view, "Overdue", 1)
    assert has_element?(view, "#chore-items .lt-item .lt-badge--warning")

    html = view |> element("#chore-items .lt-item button", "Done") |> render_click()

    assert html =~ "Chore done"
    stat(view, "Overdue", 0)
    stat(view, "Pending time", 0)
    refute has_element?(view, "#chore-items .lt-item button", "Done")
    assert has_element?(view, "#chore-items .lt-item button", "Reopen")

    assert %{status: "done", last_done_at: last_done, due_at: next_due} =
             Chores.get_chore!(scope, chore.id)

    assert last_done != nil
    assert DateTime.compare(next_due, DateTime.utc_now()) == :gt

    html = view |> element("#chore-items .lt-item button", "Reopen") |> render_click()

    assert html =~ "Chore reopened"
    stat(view, "Pending time", 30)
    assert has_element?(view, "#chore-items .lt-item button", "Done")
    assert %{status: "pending"} = Chores.get_chore!(scope, chore.id)
  end

  test "refreshes when another process changes a chore", %{conn: conn, scope: scope} do
    {:ok, view, _html} = live(conn, ~p"/chores")

    create(scope, %{
      title: "Window wipe",
      area: "office",
      frequency: "monthly",
      duration_min: 18,
      status: "pending"
    })

    _ = :sys.get_state(view.pid)

    assert item?(view, "Window wipe")
    stat(view, "Chores", 1)
  end
end
