defmodule LifeTrackerWeb.MeetingsLiveTest do
  use LifeTrackerWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  alias LifeTracker.Meetings

  @today Date.utc_today()

  setup %{conn: conn} do
    user = LifeTrackerWeb.DataCase.register_user()
    %{conn: log_in_user(conn, user), user: user, scope: LifeTrackerWeb.DataCase.scope_for(user)}
  end

  defp at(date, time \\ ~T[09:00:00]) do
    date |> DateTime.new!(time, "Etc/UTC") |> DateTime.to_iso8601()
  end

  defp stat(view, label, value) do
    assert has_element?(view, ~s(.lt-stat[data-label="#{label}"] .lt-stat__value), value)
  end

  defp item?(view, title) do
    has_element?(view, "#meeting-items .lt-card__title", title)
  end

  defp open_editor(view) do
    _html = view |> element(~s(button[phx-click="new"])) |> render_click()
    view
  end

  defp meeting_params(date, time \\ ~T[09:00:00]) do
    %{
      title: "Standup",
      status: "scheduled",
      meeting_at: at(date, time),
      duration_min: "45",
      location: "Room 2",
      attendees: "Ana, Ben",
      agenda: "Ship list",
      outcome: "Green light"
    }
  end

  test "renders the page with its key elements", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/meetings")

    assert has_element?(view, "#meeting-filters")
    assert has_element?(view, "#meeting-items")
    assert has_element?(view, ~s(button[phx-click="new"]))
    assert has_element?(view, ".lt-empty-state")
    stat(view, "Meetings", "0")
    stat(view, "Minutes", "0")
    refute has_element?(view, "#meeting-editor")
  end

  test "creates a meeting through the form", %{conn: conn, scope: scope} do
    {:ok, view, _html} = live(conn, ~p"/meetings")

    view = open_editor(view)
    assert has_element?(view, "#meeting-editor")
    assert has_element?(view, "#meeting-form")

    _html = view |> form("#meeting-form", meeting: meeting_params(@today)) |> render_submit()

    assert has_element?(view, ".lt-flash--info", "Meeting created")
    assert item?(view, "Standup")
    stat(view, "Meetings", "1")
    stat(view, "Minutes", "45")
    refute has_element?(view, "#meeting-editor")

    assert %Meetings.Meeting{
             title: "Standup",
             status: "scheduled",
             duration_min: 45,
             location: "Room 2",
             attendees: ["Ana", "Ben"]
           } = Meetings.list_meetings(scope) |> hd()
  end

  test "shows validation errors and keeps the editor open", %{conn: conn, scope: scope} do
    {:ok, view, _html} = live(conn, ~p"/meetings")

    view = open_editor(view)

    _html =
      view
      |> form("#meeting-form",
        meeting: %{
          title: "",
          status: "scheduled",
          meeting_at: at(@today),
          duration_min: "600"
        }
      )
      |> render_submit()

    assert has_element?(view, ".lt-flash--error", "Could not create meeting")
    assert has_element?(view, "#meeting-editor")
    assert has_element?(view, ".lt-field__error", "can't be blank")

    _changed =
      view
      |> form("#meeting-form", meeting: %{title: "Standup"})
      |> render_change()

    assert has_element?(view, ".lt-flash--error", "Could not create meeting")
    assert has_element?(view, "#meeting-editor")
    assert Meetings.list_meetings(scope) == []
  end

  test "edits and saves an existing meeting", %{conn: conn, scope: scope} do
    {:ok, meeting} =
      Meetings.create_meeting(scope, %{
        title: "Planning",
        status: "scheduled",
        meeting_at: DateTime.new!(@today, ~T[11:00:00], "Etc/UTC"),
        duration_min: 60,
        location: "Room 1",
        attendees: ["Ana"],
        agenda: "Roadmap"
      })

    {:ok, view, _html} = live(conn, ~p"/meetings")

    stat(view, "Minutes", "60")

    _html = view |> element(~s(button[phx-click="edit"])) |> render_click()
    assert has_element?(view, "#meeting-editor")
    assert has_element?(view, "#meeting-form")

    _html =
      view
      |> form("#meeting-form",
        meeting: %{
          title: "Planning",
          status: "completed",
          meeting_at: at(@today, ~T[11:00:00]),
          duration_min: "90",
          location: "Room 1",
          attendees: "Ana, Ben, Cara",
          outcome: "Scope locked"
        }
      )
      |> render_submit()

    assert has_element?(view, ".lt-flash--info", "Meeting updated")
    stat(view, "Minutes", "90")
    refute has_element?(view, "#meeting-editor")

    assert %{
             title: "Planning",
             status: "completed",
             duration_min: 90,
             attendees: ["Ana", "Ben", "Cara"]
           } =
             Meetings.get_meeting!(scope, meeting.id)
  end

  test "cancel closes the editor without saving", %{conn: conn, scope: scope} do
    {:ok, view, _html} = live(conn, ~p"/meetings")

    view = open_editor(view)
    assert has_element?(view, "#meeting-editor")

    _html = view |> element(~s(button[phx-click="cancel"])) |> render_click()

    assert has_element?(view, ~s(button[phx-click="new"]), "New meeting")
    refute has_element?(view, "#meeting-editor")
    assert Meetings.list_meetings(scope) == []
  end

  test "marks a meeting completed", %{conn: conn, scope: scope} do
    {:ok, meeting} =
      Meetings.create_meeting(scope, %{
        title: "Retro",
        status: "scheduled",
        meeting_at: DateTime.new!(@today, ~T[15:00:00], "Etc/UTC"),
        duration_min: 30
      })

    {:ok, view, _html} = live(conn, ~p"/meetings")

    _html =
      view |> element(~s(button[phx-click="mark"][phx-value-value="completed"])) |> render_click()

    assert has_element?(view, ".lt-flash--info", "Meeting completed")
    assert Meetings.get_meeting!(scope, meeting.id).status == "completed"
  end

  test "deletes a meeting", %{conn: conn, scope: scope} do
    {:ok, meeting} =
      Meetings.create_meeting(scope, %{
        title: "Sync",
        status: "scheduled",
        meeting_at: DateTime.new!(@today, ~T[16:00:00], "Etc/UTC"),
        duration_min: 20
      })

    {:ok, view, _html} = live(conn, ~p"/meetings")

    stat(view, "Meetings", "1")

    _html = view |> element(~s(button[phx-click="delete"])) |> render_click()

    assert has_element?(view, ".lt-flash--info", "Meeting deleted")
    stat(view, "Meetings", "0")
    refute item?(view, "Sync")
    assert Meetings.list_meetings(scope) == []
    assert_raise Ecto.NoResultsError, fn -> Meetings.get_meeting!(scope, meeting.id) end
  end

  test "filters by status", %{conn: conn, scope: scope} do
    {:ok, _} =
      Meetings.create_meeting(scope, %{
        title: "Kickoff",
        status: "scheduled",
        meeting_at: DateTime.new!(@today, ~T[09:00:00], "Etc/UTC"),
        duration_min: 40
      })

    {:ok, _} =
      Meetings.create_meeting(scope, %{
        title: "Wrap up",
        status: "completed",
        meeting_at: DateTime.new!(@today, ~T[17:00:00], "Etc/UTC"),
        duration_min: 25
      })

    {:ok, view, _html} = live(conn, ~p"/meetings")

    stat(view, "Meetings", "2")

    _html = view |> element("#meeting-filters button", "Completed") |> render_click()

    assert item?(view, "Wrap up")
    refute item?(view, "Kickoff")
    stat(view, "Meetings", "1")
    stat(view, "Minutes", "25")

    _html = view |> element("#meeting-filters button", "All statuses") |> render_click()

    assert item?(view, "Wrap up")
    assert item?(view, "Kickoff")
    stat(view, "Meetings", "2")
  end

  test "switches between today and all days", %{conn: conn, scope: scope} do
    yesterday = Date.add(@today, -1)

    {:ok, _} =
      Meetings.create_meeting(scope, %{
        title: "Yesterday review",
        status: "completed",
        meeting_at: DateTime.new!(yesterday, ~T[18:00:00], "Etc/UTC"),
        duration_min: 50
      })

    {:ok, _} =
      Meetings.create_meeting(scope, %{
        title: "Today standup",
        status: "scheduled",
        meeting_at: DateTime.new!(@today, ~T[09:30:00], "Etc/UTC"),
        duration_min: 15
      })

    {:ok, view, _html} = live(conn, ~p"/meetings")

    stat(view, "Meetings", "2")

    _html = view |> element("#meeting-filters button", "Today") |> render_click()

    assert item?(view, "Today standup")
    refute item?(view, "Yesterday review")
    stat(view, "Meetings", "1")
    stat(view, "Minutes", "15")

    _html = view |> element("#meeting-filters button", "All days") |> render_click()

    assert item?(view, "Today standup")
    assert item?(view, "Yesterday review")
    stat(view, "Meetings", "2")
    stat(view, "Minutes", "65")
  end

  test "refreshes when another process creates a meeting", %{conn: conn, scope: scope} do
    {:ok, view, _html} = live(conn, ~p"/meetings")

    {:ok, _} =
      Meetings.create_meeting(scope, %{
        title: "External sync",
        status: "scheduled",
        meeting_at: DateTime.new!(@today, ~T[13:00:00], "Etc/UTC"),
        duration_min: 35
      })

    _ = :sys.get_state(view.pid)

    assert item?(view, "External sync")
    stat(view, "Meetings", "1")
    stat(view, "Minutes", "35")
  end
end
