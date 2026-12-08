defmodule LifeTrackerWeb.MusicLiveTest do
  use LifeTrackerWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  alias LifeTracker.Music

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

  defp track(scope, attrs \\ %{}) do
    {:ok, track} =
      Music.create_track(
        scope,
        Map.merge(
          %{
            title: "Midnight Run",
            artist: "Neon Fields",
            album: "After Hours",
            genre: "synthwave",
            duration_sec: 240,
            rating: 3,
            play_count: 2,
            favorite: false,
            listened_at: DateTime.new!(@today, ~T[08:00:00], "Etc/UTC")
          },
          attrs
        )
      )

    track
  end

  defp open_editor(view) do
    render_click(view |> element(~s(.lt-row .lt-btn--primary)))
    assert has_element?(view, "#music-editor")
    assert has_element?(view, "#music-form")
    view
  end

  defp params(overrides \\ %{}) do
    Map.merge(
      %{
        "title" => "Long Drive",
        "artist" => "Slow Static",
        "album" => "Highway",
        "genre" => "rock",
        "duration_sec" => "300",
        "rating" => "4",
        "play_count" => "6",
        "favorite" => "true",
        "listened_at" => DateTime.new!(@today, ~T[10:00:00], "Etc/UTC") |> DateTime.to_iso8601()
      },
      overrides
    )
  end

  test "renders the page with its key elements", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/music")

    assert has_element?(view, "#music-filters")
    assert has_element?(view, "#music-items")
    assert has_element?(view, ".lt-empty-state")
    refute has_element?(view, "#music-editor")
    assert stat(view, "Tracks") == "0"
    assert stat(view, "Minutes") == "0"
    assert stat(view, "This week") == "0"
    assert stat(view, "Favorites") == "0"
  end

  test "lists existing tracks and totals", %{conn: conn, scope: scope} do
    track(scope, %{title: "Midnight Run", duration_sec: 240, favorite: true})
    track(scope, %{title: "Slow Drive", genre: "rock", duration_sec: 180})

    {:ok, view, _html} = live(conn, ~p"/music")

    assert has_element?(view, "#music-items")
    refute has_element?(view, ".lt-empty-state")
    assert stat(view, "Tracks") == "2"
    assert stat(view, "Minutes") == "7"
    assert stat(view, "This week") == "7"
    assert stat(view, "Favorites") == "1"
    assert view |> element("#music-items") |> render() =~ "Midnight Run"
  end

  test "creates a track through the form", %{conn: conn, scope: scope} do
    {:ok, view, _html} = live(conn, ~p"/music")

    view = open_editor(view)

    html =
      view
      |> form("#music-form", track: params())
      |> render_submit()

    assert html =~ "Track added"
    assert stat(view, "Tracks") == "1"
    assert stat(view, "Minutes") == "5"
    assert stat(view, "Favorites") == "1"
    assert view |> element("#music-items") |> render() =~ "Long Drive"
    refute has_element?(view, "#music-editor")

    assert [created] = Music.list_tracks(scope)
    assert created.title == "Long Drive"
    assert created.artist == "Slow Static"
    assert created.album == "Highway"
    assert created.genre == "rock"
    assert created.duration_sec == 300
    assert created.rating == 4
    assert created.play_count == 6
    assert created.favorite == true
    assert created.user_id == scope.user.id
  end

  test "shows validation errors and keeps the editor open", %{conn: conn, scope: scope} do
    {:ok, view, _html} = live(conn, ~p"/music")

    view = open_editor(view)

    html =
      view
      |> form("#music-form", track: params(%{"duration_sec" => "0"}))
      |> render_submit()

    assert html =~ "Could not add track"
    assert has_element?(view, "#music-editor")
    assert html =~ "must be greater than 0"
    assert stat(view, "Tracks") == "0"
    assert Music.list_tracks(scope) == []

    html =
      view
      |> form("#music-form", track: params(%{"rating" => "9"}))
      |> render_submit()

    assert html =~ "Could not add track"
    assert html =~ "must be less than or equal to 5"
    assert Music.list_tracks(scope) == []
  end

  test "live validation updates the form on change", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/music")

    view = open_editor(view)

    _html =
      view
      |> form("#music-form", track: params(%{"title" => ""}))
      |> render_change()

    assert has_element?(view, "#music-form")
    assert has_element?(view, "#track_title.lt-input--error")
    assert has_element?(view, "#music-form .lt-field__error")
  end

  test "cancel closes the editor", %{conn: conn, scope: scope} do
    {:ok, view, _html} = live(conn, ~p"/music")

    view = open_editor(view)

    render_click(view |> element("#music-form button", "Cancel"))

    refute has_element?(view, "#music-editor")
    assert Music.list_tracks(scope) == []
  end

  test "favorite checkbox round-trips checked and unchecked", %{conn: conn, scope: scope} do
    {:ok, view, _html} = live(conn, ~p"/music")

    view = open_editor(view)

    html =
      view
      |> form("#music-form", track: params(%{"favorite" => "true"}))
      |> render_submit()

    assert html =~ "Track added"
    assert stat(view, "Favorites") == "1"

    [created] = Music.list_tracks(scope)
    assert created.favorite == true

    render_click(view |> element("#tracks-#{created.id} .lt-btn--ghost", "Edit"))

    assert has_element?(view, "#music-editor")
    assert has_element?(view, "#track_favorite[checked]")

    html =
      view
      |> form("#music-form", track: params(%{"favorite" => "false"}))
      |> render_submit()

    assert html =~ "Track updated"
    assert stat(view, "Favorites") == "0"
    assert Music.get_track!(scope, created.id).favorite == false
  end

  test "edits and saves an existing track", %{conn: conn, scope: scope} do
    track = track(scope, %{title: "Midnight Run", duration_sec: 240, rating: 2})

    {:ok, view, _html} = live(conn, ~p"/music")

    render_click(view |> element("#tracks-#{track.id} .lt-btn--ghost", "Edit"))

    assert has_element?(view, "#music-editor")
    assert view |> element("#music-form #track_title") |> render() =~ "Midnight Run"

    html =
      view
      |> form("#music-form",
        track: %{
          "title" => "Midnight Run (remix)",
          "artist" => "Neon Fields",
          "genre" => "synthwave",
          "duration_sec" => "300",
          "rating" => "5",
          "play_count" => "9",
          "favorite" => "true",
          "listened_at" => DateTime.new!(@today, ~T[08:00:00], "Etc/UTC") |> DateTime.to_iso8601()
        }
      )
      |> render_submit()

    assert html =~ "Track updated"
    assert stat(view, "Minutes") == "5"
    assert stat(view, "Favorites") == "1"
    refute has_element?(view, "#music-editor")

    updated = Music.get_track!(scope, track.id)
    assert updated.title == "Midnight Run (remix)"
    assert updated.duration_sec == 300
    assert updated.rating == 5
    assert updated.play_count == 9
    assert updated.favorite == true
  end

  test "failed edit keeps the row unchanged", %{conn: conn, scope: scope} do
    track = track(scope, %{title: "Midnight Run", duration_sec: 240})

    {:ok, view, _html} = live(conn, ~p"/music")

    render_click(view |> element("#tracks-#{track.id} .lt-btn--ghost", "Edit"))

    html =
      view
      |> form("#music-form", track: %{"duration_sec" => "3600"})
      |> render_submit()

    assert html =~ "Could not update track"
    assert has_element?(view, "#music-editor")
    assert Music.get_track!(scope, track.id).duration_sec == 240
  end

  test "deletes a track", %{conn: conn, scope: scope} do
    track = track(scope)

    {:ok, view, _html} = live(conn, ~p"/music")

    assert stat(view, "Tracks") == "1"

    html = render_click(view |> element("#tracks-#{track.id} .lt-btn--danger"))

    assert html =~ "Track deleted"
    assert stat(view, "Tracks") == "0"
    assert has_element?(view, ".lt-empty-state")
    assert Music.list_tracks(scope) == []
  end

  test "rates a track and updates the totals", %{conn: conn, scope: scope} do
    track = track(scope, %{title: "Midnight Run", rating: 2, favorite: false})

    {:ok, view, _html} = live(conn, ~p"/music")

    assert stat(view, "Favorites") == "0"

    html = render_click(view |> element("#tracks-#{track.id} .lt-btn--ghost", "5"))

    assert html =~ "Rated 5/5"
    assert stat(view, "Favorites") == "1"

    rated = Music.get_track!(scope, track.id)
    assert rated.rating == 5
    assert rated.favorite == true
  end

  test "filters by genre", %{conn: conn, scope: scope} do
    track(scope, %{title: "Midnight Run", genre: "synthwave"})
    track(scope, %{title: "Long Drive", genre: "rock"})

    {:ok, view, _html} = live(conn, ~p"/music")

    html = render_click(view |> element("#music-filters button", "Synthwave"))

    assert html =~ "Midnight Run"
    refute html =~ "Long Drive"
    assert stat(view, "Tracks") == "1"
    assert stat(view, "Minutes") == "4"

    html = render_click(view |> element("#music-filters button", "Rock"))

    assert html =~ "Long Drive"
    refute html =~ "Midnight Run"
    assert stat(view, "Tracks") == "1"

    html = render_click(view |> element("#music-filters button", "All genres"))

    assert html =~ "Midnight Run"
    assert html =~ "Long Drive"
    assert stat(view, "Tracks") == "2"
  end

  test "filters by favorites", %{conn: conn, scope: scope} do
    track(scope, %{title: "Midnight Run", favorite: true})
    track(scope, %{title: "Long Drive", favorite: false})

    {:ok, view, _html} = live(conn, ~p"/music")

    html = render_click(view |> element("#music-filters button", "Favorites"))

    assert html =~ "Midnight Run"
    refute html =~ "Long Drive"
    assert stat(view, "Tracks") == "1"
    assert stat(view, "Favorites") == "1"

    html = render_click(view |> element("#music-filters button", "All tracks"))

    assert html =~ "Midnight Run"
    assert html =~ "Long Drive"
    assert stat(view, "Tracks") == "2"
  end

  test "refreshes when another process changes a track", %{conn: conn, scope: scope} do
    {:ok, view, _html} = live(conn, ~p"/music")

    {:ok, _} =
      Music.create_track(scope, %{
        title: "External track",
        artist: "Other Artist",
        duration_sec: 120,
        listened_at: DateTime.new!(@today, ~T[07:00:00], "Etc/UTC")
      })

    _ = :sys.get_state(view.pid)

    assert stat(view, "Tracks") == "1"
    assert view |> element("#music-items") |> render() =~ "External track"
  end
end
