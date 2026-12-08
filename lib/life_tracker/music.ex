defmodule LifeTracker.Music do
  import Ecto.Query, warn: false

  alias LifeTracker.Events
  alias LifeTracker.Music.Track
  alias LifeTracker.Repo
  alias LifeTracker.Scope
  alias LifeTracker.Time

  def list_tracks(%Scope{} = scope, opts \\ []) do
    genre = Keyword.get(opts, :genre)
    favorites = Keyword.get(opts, :favorites)
    limit = Keyword.get(opts, :limit, 100)

    Track
    |> Scope.restrict(scope)
    |> where_query(genre, favorites)
    |> order_by([t], desc: t.listened_at)
    |> limit(^limit)
    |> Repo.all()
  end

  defp where_query(query, nil, nil), do: query
  defp where_query(query, genre, nil), do: where(query, [t], t.genre == ^genre)
  defp where_query(query, nil, favorites), do: where(query, [t], t.favorite == ^favorites)

  defp where_query(query, genre, favorites) do
    query
    |> where([t], t.genre == ^genre)
    |> where([t], t.favorite == ^favorites)
  end

  def get_track!(%Scope{} = scope, id) do
    Track
    |> Scope.restrict(scope)
    |> Repo.get!(id)
  end

  def create_track(%Scope{} = scope, attrs \\ %{}) do
    result =
      %Track{}
      |> Track.changeset(attrs)
      |> Ecto.Changeset.put_change(:user_id, Scope.user_id(scope))
      |> Repo.insert()

    case result do
      {:ok, track} ->
        Events.broadcast("tracks", Scope.user_id(scope), :created, track)
        {:ok, track}

      {:error, changeset} ->
        {:error, changeset}
    end
  end

  def update_track(%Scope{} = scope, %Track{} = track, attrs) do
    Scope.assert_owner(track, scope)

    case track |> Track.changeset(attrs) |> Repo.update() do
      {:ok, updated} ->
        Events.broadcast("tracks", Scope.user_id(scope), :updated, updated)
        {:ok, updated}

      {:error, changeset} ->
        {:error, changeset}
    end
  end

  def rate_track(%Scope{} = scope, %Track{} = track, rating) do
    update_track(scope, track, %{rating: rating, favorite: rating >= 4})
  end

  def delete_track(%Scope{} = scope, %Track{} = track) do
    Scope.assert_owner(track, scope)
    {:ok, deleted} = Repo.delete(track)
    Events.broadcast("tracks", Scope.user_id(scope), :deleted, deleted)
    {:ok, deleted}
  end

  def change_track(%Track{} = track, attrs \\ %{}) do
    Track.changeset(track, attrs)
  end

  @doc "Listening minutes for the week containing `date`, summed in SQL."
  def weekly_minutes(%Scope{} = scope, date \\ Date.utc_today()) do
    {_, _, start_dt, stop_dt} = Time.week_window(date)

    Track
    |> Scope.restrict(scope)
    |> where([t], t.listened_at >= ^start_dt and t.listened_at <= ^stop_dt)
    |> select([t], sum(coalesce(t.duration_sec, 0)))
    |> Repo.one()
    |> case do
      nil -> 0
      seconds -> div(seconds, 60)
    end
  end

  def genres(%Scope{} = scope) do
    Track
    |> Scope.restrict(scope)
    |> select([t], t.genre)
    |> distinct(true)
    |> Repo.all()
    |> Enum.reject(&is_nil/1)
    |> Enum.sort()
  end
end
