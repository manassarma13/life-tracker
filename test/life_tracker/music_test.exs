defmodule LifeTracker.MusicTest do
  use LifeTrackerWeb.DataCase, async: true

  alias LifeTracker.Scope
  alias LifeTracker.Events
  alias LifeTracker.Music
  alias LifeTracker.Music.Track
  alias LifeTrackerWeb.DataCase

  @today Date.utc_today()

  defp track_attrs(scope, overrides \\ %{}) do
    Map.merge(
      %{
        title: "Night Drive",
        artist: "Halcyon",
        album: "Neon",
        genre: "electronic",
        duration_sec: 240,
        rating: 3,
        play_count: 2,
        favorite: false,
        listened_at: DateTime.new!(@today, ~T[18:00:00], "Etc/UTC")
      },
      Map.new(overrides)
    )
    |> then(&Music.create_track(scope, &1))
  end

  describe "tracks" do
    test "create_track/2 with valid data creates a track owned by the user" do
      scope = DataCase.scope_for(DataCase.register_user())

      assert {:ok, track} = track_attrs(scope)
      assert track.title == "Night Drive"
      assert track.artist == "Halcyon"
      assert track.duration_sec == 240
      assert track.user_id == scope.user.id
    end

    test "create_track/2 applies defaults" do
      scope = DataCase.scope_for(DataCase.register_user())

      {:ok, track} =
        Music.create_track(scope, %{
          title: "Slow Air",
          artist: "Mellow",
          listened_at: DateTime.new!(@today, ~T[09:00:00], "Etc/UTC")
        })

      assert track.duration_sec == 210
      assert track.rating == 0
      assert track.play_count == 1
      assert track.favorite == false
    end

    test "create_track/2 requires title, artist, and listened_at" do
      scope = DataCase.scope_for(DataCase.register_user())

      assert {:error, changeset} = Music.create_track(scope, %{})
      assert errors_on(changeset) |> Map.keys() |> Enum.sort() == [:artist, :listened_at, :title]
    end

    test "create_track/2 rejects out-of-range duration and rating" do
      scope = DataCase.scope_for(DataCase.register_user())

      assert {:error, changeset} = track_attrs(scope, duration_sec: 0)
      assert "must be greater than 0" in errors_on(changeset).duration_sec

      assert {:error, changeset} = track_attrs(scope, rating: 6)
      assert "must be less than or equal to 5" in errors_on(changeset).rating
    end

    test "update_track/3 and delete_track/2" do
      scope = DataCase.scope_for(DataCase.register_user())
      {:ok, track} = track_attrs(scope)

      assert {:ok, updated} = Music.update_track(scope, track, %{album: "Neon II"})
      assert updated.album == "Neon II"
      assert {:ok, _} = Music.delete_track(scope, updated)
      assert Music.list_tracks(scope) == []
    end

    test "change_track/2 returns a changeset" do
      scope = DataCase.scope_for(DataCase.register_user())
      {:ok, track} = track_attrs(scope)

      assert %Ecto.Changeset{} = Music.change_track(track, %{rating: 5})
    end
  end

  describe "rate_track/3" do
    test "a high rating marks the track favorite" do
      scope = DataCase.scope_for(DataCase.register_user())
      {:ok, track} = track_attrs(scope, rating: 2)

      assert {:ok, rated} = Music.rate_track(scope, track, 5)
      assert rated.rating == 5
      assert rated.favorite == true
    end

    test "a low rating clears the favorite flag" do
      scope = DataCase.scope_for(DataCase.register_user())
      {:ok, track} = track_attrs(scope, rating: 5, favorite: true)

      assert {:ok, rated} = Music.rate_track(scope, track, 2)
      assert rated.rating == 2
      assert rated.favorite == false
    end

    test "rejects a rating above the scale" do
      scope = DataCase.scope_for(DataCase.register_user())
      {:ok, track} = track_attrs(scope)

      assert {:error, changeset} = Music.rate_track(scope, track, 9)
      assert "must be less than or equal to 5" in errors_on(changeset).rating
    end
  end

  describe "list_tracks/2" do
    test "filters by genre and favorites" do
      scope = DataCase.scope_for(DataCase.register_user())
      {:ok, _} = track_attrs(scope)
      {:ok, _} = track_attrs(scope, title: "Old Soul", genre: "jazz")
      {:ok, _} = track_attrs(scope, title: "Loved", genre: "jazz", favorite: true)

      assert [%{title: "Night Drive"}] = Music.list_tracks(scope, genre: "electronic")

      assert Enum.map(Music.list_tracks(scope, genre: "jazz"), & &1.title) |> Enum.sort() == [
               "Loved",
               "Old Soul"
             ]

      assert [%{title: "Loved"}] = Music.list_tracks(scope, favorites: true)

      assert Enum.map(Music.list_tracks(scope, favorites: false), & &1.title) |> Enum.sort() == [
               "Night Drive",
               "Old Soul"
             ]

      assert [%{title: "Loved"}] = Music.list_tracks(scope, genre: "jazz", favorites: true)
    end

    test "orders by most recent listen" do
      scope = DataCase.scope_for(DataCase.register_user())

      {:ok, _} =
        track_attrs(scope,
          title: "Earlier",
          listened_at: DateTime.new!(@today, ~T[10:00:00], "Etc/UTC")
        )

      {:ok, _} =
        track_attrs(scope,
          title: "Later",
          listened_at: DateTime.new!(@today, ~T[22:00:00], "Etc/UTC")
        )

      assert Enum.map(Music.list_tracks(scope), & &1.title) == ["Later", "Earlier"]
    end
  end

  describe "weekly_minutes/2" do
    test "counts listens inside the current ISO week" do
      scope = DataCase.scope_for(DataCase.register_user())
      {:ok, _} = track_attrs(scope, duration_sec: 240)

      {:ok, _} =
        track_attrs(scope,
          title: "Last week",
          duration_sec: 300,
          listened_at: DateTime.new!(Date.add(@today, -14), ~T[12:00:00], "Etc/UTC")
        )

      assert Music.weekly_minutes(scope, @today) == 4
    end
  end

  describe "genres/1" do
    test "returns distinct sorted genres from the given list" do
      scope = DataCase.scope_for(DataCase.register_user())
      {:ok, _} = track_attrs(scope, genre: "jazz")
      {:ok, _} = track_attrs(scope, title: "Second", genre: "electronic")
      {:ok, _} = track_attrs(scope, title: "Third", genre: "jazz")

      assert Music.genres(scope) == ["electronic", "jazz"]
      assert Music.genres(DataCase.scope_for(DataCase.register_user())) == []
    end
  end

  describe "tenancy" do
    test "another user's tracks never appear in lists or aggregates" do
      scope = DataCase.scope_for(DataCase.register_user())
      other = DataCase.register_user()
      other_scope = DataCase.scope_for(other)

      {:ok, mine} = track_attrs(scope, title: "Mine")
      {:ok, theirs} = track_attrs(other_scope, title: "Theirs", genre: "ambient")

      assert Enum.map(Music.list_tracks(scope), & &1.title) == ["Mine"]
      assert Music.weekly_minutes(scope, @today) == 4
      assert Music.genres(scope) == ["electronic"]
      assert Music.genres(other_scope) == ["ambient"]

      assert_raise Ecto.NoResultsError, fn ->
        Music.get_track!(scope, theirs.id)
      end

      assert_raise RuntimeError, "row does not belong to the current user", fn ->
        Music.update_track(scope, theirs, %{title: "stolen"})
      end

      assert_raise RuntimeError, "row does not belong to the current user", fn ->
        Music.delete_track(scope, theirs)
      end

      assert Music.get_track!(scope, mine.id).title == "Mine"
      assert Music.get_track!(other_scope, theirs.id).title == "Theirs"
    end
  end

  describe "realtime" do
    test "create, rate, and delete broadcast track changes" do
      scope = DataCase.scope_for(DataCase.register_user())
      Events.subscribe("tracks", Scope.user_id(scope))

      {:ok, track} = track_attrs(scope)
      assert_receive {:changed, "tracks", :created, %{id: id}}

      {:ok, rated} = Music.rate_track(scope, track, 5)
      assert_receive {:changed, "tracks", :updated, %{id: ^id, rating: 5}}

      {:ok, _} = Music.delete_track(scope, rated)
      assert_receive {:changed, "tracks", :deleted, %{id: ^id}}
    end
  end

  describe "activity/1" do
    test "classifies by rating and play count" do
      assert Track.activity(%Track{rating: 4, play_count: 1}) == "heavy"
      assert Track.activity(%Track{rating: 2, play_count: 6}) == "active"
      assert Track.activity(%Track{rating: 1, play_count: 2}) == "light"
    end
  end
end
