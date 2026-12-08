defmodule LifeTrackerWeb.GamingLiveTest do
  use LifeTrackerWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  alias LifeTracker.Gaming

  @today Date.utc_today()

  setup %{conn: conn} do
    user = LifeTrackerWeb.DataCase.register_user()
    %{conn: log_in_user(conn, user), user: user, scope: LifeTrackerWeb.DataCase.scope_for(user)}
  end

  defp stat(view, label) do
    html = view |> element(~s(.lt-stat[data-label="#{label}"] .lt-stat__value)) |> render()
    [_, value] = Regex.run(~r{<strong[^>]*>(.*?)</strong>}, html)
    value
  end

  defp session(scope, attrs \\ %{}) do
    {:ok, session} =
      Gaming.create_session(
        scope,
        Map.merge(
          %{
            game: "Civilization VI",
            platform: "pc",
            duration_min: 45,
            outcome: "win",
            score: 1200,
            session_at: DateTime.new!(@today, ~T[08:00:00], "Etc/UTC")
          },
          attrs
        )
      )

    session
  end

  defp params(overrides \\ %{}) do
    Map.merge(
      %{
        "game" => "Hades II",
        "platform" => "console",
        "outcome" => "loss",
        "duration_min" => "60",
        "score" => "350",
        "notes" => "first run",
        "session_at" => DateTime.new!(@today, ~T[10:00:00], "Etc/UTC") |> DateTime.to_iso8601()
      },
      overrides
    )
  end

  defp open_editor(view) do
    render_click(view |> element(~s(.lt-row .lt-btn--primary), "Log session"))
    assert has_element?(view, "#session-editor")
    assert has_element?(view, "#session-form")
    view
  end

  test "renders the page with its key elements", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/gaming")

    assert has_element?(view, "#gaming-filters")
    assert has_element?(view, "#session-items")
    assert has_element?(view, ".lt-empty-state")
    refute has_element?(view, "#session-editor")
    assert stat(view, "Sessions") == "0"
    assert stat(view, "Minutes") == "0"
    assert stat(view, "Wins") == "0"
  end

  test "lists existing sessions with totals", %{conn: conn, scope: scope} do
    session(scope, %{game: "Civilization VI", duration_min: 45, outcome: "win"})

    session(scope, %{
      game: "Tetris",
      platform: "handheld",
      duration_min: 30,
      outcome: "draw",
      score: nil
    })

    {:ok, view, _html} = live(conn, ~p"/gaming")

    assert has_element?(view, "#session-items")
    refute has_element?(view, ".lt-empty-state")
    assert stat(view, "Sessions") == "2"
    assert stat(view, "Minutes") == "75"
    assert stat(view, "Wins") == "1"
    assert view |> element("#session-items") |> render() =~ "Tetris"
  end

  test "creates a session through the form", %{conn: conn, scope: scope} do
    {:ok, view, _html} = live(conn, ~p"/gaming")

    view = open_editor(view)

    html =
      view
      |> form("#session-form", session: params())
      |> render_submit()

    assert html =~ "Session logged"
    assert stat(view, "Sessions") == "1"
    assert stat(view, "Minutes") == "60"
    assert stat(view, "Wins") == "0"
    assert view |> element("#session-items") |> render() =~ "Hades II"
    refute has_element?(view, "#session-editor")

    assert [created] = Gaming.list_sessions(scope)
    assert created.game == "Hades II"
    assert created.platform == "console"
    assert created.outcome == "loss"
    assert created.duration_min == 60
    assert created.score == 350
    assert created.notes == "first run"
    assert created.user_id == scope.user.id
  end

  test "rejects invalid params and keeps the editor open", %{conn: conn, scope: scope} do
    {:ok, view, _html} = live(conn, ~p"/gaming")

    view = open_editor(view)

    html =
      view
      |> form("#session-form", session: params(%{"duration_min" => "0"}))
      |> render_submit()

    assert html =~ "Could not log session"
    assert has_element?(view, "#session-editor")
    assert view |> element(".lt-field__error") |> render() =~ "greater than 0"
    assert stat(view, "Sessions") == "0"
    assert Gaming.list_sessions(scope) == []

    html =
      view
      |> form("#session-form", session: params(%{"game" => String.duplicate("a", 121)}))
      |> render_submit()

    assert html =~ "Could not log session"
    assert has_element?(view, "#session-editor")
    assert view |> element(".lt-field__error") |> render() =~ "at most 120"
    assert Gaming.list_sessions(scope) == []

    html =
      view
      |> form("#session-form", session: params(%{"score" => "-5"}))
      |> render_submit()

    assert html =~ "Could not log session"
    assert has_element?(view, "#session-editor")
    assert view |> element(".lt-field__error") |> render() =~ "greater than or equal to 0"
    assert Gaming.list_sessions(scope) == []
  end

  test "live validation reports errors on change", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/gaming")

    view = open_editor(view)

    _ =
      view
      |> form("#session-form", session: params(%{"game" => ""}))
      |> render_change()

    assert has_element?(view, "#session-form")
    assert has_element?(view, ".lt-field__error")
    assert view |> element(".lt-field__error") |> render() =~ "blank"
  end

  test "cancel closes the editor", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/gaming")

    view = open_editor(view)

    render_click(view |> element("#session-form button", "Cancel"))

    refute has_element?(view, "#session-editor")
  end

  test "edits and saves an existing session", %{conn: conn, scope: scope} do
    row =
      session(scope, %{game: "Civilization VI", duration_min: 45, outcome: "win", score: 1200})

    {:ok, view, _html} = live(conn, ~p"/gaming")

    render_click(view |> element("#sessions-#{row.id} .lt-btn--ghost", "Edit"))

    assert has_element?(view, "#session-editor")
    assert view |> element("#session-form #session_game") |> render() =~ "Civilization VI"

    html =
      view
      |> form("#session-form",
        session: %{
          "game" => "Civilization VI",
          "platform" => "pc",
          "outcome" => "loss",
          "duration_min" => "55",
          "score" => "900",
          "notes" => "rebalanced",
          "session_at" => DateTime.new!(@today, ~T[08:00:00], "Etc/UTC") |> DateTime.to_iso8601()
        }
      )
      |> render_submit()

    assert html =~ "Session updated"
    assert stat(view, "Minutes") == "55"
    assert stat(view, "Wins") == "0"
    refute has_element?(view, "#session-editor")

    updated = Gaming.get_session!(scope, row.id)
    assert updated.duration_min == 55
    assert updated.outcome == "loss"
    assert updated.score == 900
    assert updated.notes == "rebalanced"
  end

  test "a failed edit leaves the row unchanged", %{conn: conn, scope: scope} do
    row = session(scope, %{duration_min: 45})

    {:ok, view, _html} = live(conn, ~p"/gaming")

    render_click(view |> element("#sessions-#{row.id} .lt-btn--ghost", "Edit"))

    html =
      view
      |> form("#session-form", session: %{"duration_min" => "900"})
      |> render_submit()

    assert html =~ "Could not update session"
    assert has_element?(view, "#session-editor")
    assert Gaming.get_session!(scope, row.id).duration_min == 45
  end

  test "deletes a session", %{conn: conn, scope: scope} do
    row = session(scope)

    {:ok, view, _html} = live(conn, ~p"/gaming")

    assert stat(view, "Sessions") == "1"

    html = render_click(view |> element("#sessions-#{row.id} .lt-btn--danger"))

    assert html =~ "Session deleted"
    assert stat(view, "Sessions") == "0"
    assert stat(view, "Minutes") == "0"
    assert stat(view, "Wins") == "0"
    assert has_element?(view, ".lt-empty-state")
    assert Gaming.list_sessions(scope) == []
  end

  test "filters by game and platform", %{conn: conn, scope: scope} do
    session(scope, %{game: "Civilization VI", platform: "pc", duration_min: 45, outcome: "win"})
    session(scope, %{game: "Tetris", platform: "handheld", duration_min: 30, outcome: "loss"})

    {:ok, view, _html} = live(conn, ~p"/gaming")

    render_click(view |> element("#gaming-filters button", "Civilization VI"))

    assert has_element?(view, "#session-items .lt-item__title", "Civilization VI")
    refute has_element?(view, "#session-items .lt-item__title", "Tetris")
    assert stat(view, "Sessions") == "1"
    assert stat(view, "Minutes") == "45"
    assert stat(view, "Wins") == "1"

    render_click(view |> element("#gaming-filters button", "All games"))

    assert has_element?(view, "#session-items .lt-item__title", "Civilization VI")
    assert has_element?(view, "#session-items .lt-item__title", "Tetris")
    assert stat(view, "Sessions") == "2"

    render_click(view |> element("#gaming-filters button", "Handheld"))

    assert has_element?(view, "#session-items .lt-item__title", "Tetris")
    refute has_element?(view, "#session-items .lt-item__title", "Civilization VI")
    assert stat(view, "Sessions") == "1"
    assert stat(view, "Wins") == "0"

    render_click(view |> element("#gaming-filters button", "All platforms"))

    assert stat(view, "Sessions") == "2"
  end

  test "refreshes when another process changes a session", %{conn: conn, scope: scope} do
    {:ok, view, _html} = live(conn, ~p"/gaming")

    {:ok, _} =
      Gaming.create_session(scope, %{
        game: "External run",
        platform: "mobile",
        duration_min: 20,
        outcome: "draw",
        session_at: DateTime.new!(@today, ~T[07:00:00], "Etc/UTC")
      })

    _ = :sys.get_state(view.pid)

    assert stat(view, "Sessions") == "1"
    assert view |> element("#session-items") |> render() =~ "External run"
  end
end
