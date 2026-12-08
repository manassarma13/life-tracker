defmodule LifeTracker.Gaming do
  import Ecto.Query, warn: false

  alias LifeTracker.Events
  alias LifeTracker.Gaming.Session
  alias LifeTracker.Repo
  alias LifeTracker.Scope
  alias LifeTracker.Time

  def list_sessions(%Scope{} = scope, opts \\ []) do
    game = Keyword.get(opts, :game)
    platform = Keyword.get(opts, :platform)
    limit = Keyword.get(opts, :limit, 100)

    Session
    |> Scope.restrict(scope)
    |> where_query(game, platform)
    |> order_by([s], desc: s.session_at)
    |> limit(^limit)
    |> Repo.all()
  end

  defp where_query(query, nil, nil), do: query

  defp where_query(query, nil, platform) do
    where(query, [s], s.platform == ^platform)
  end

  defp where_query(query, game, platform) do
    query
    |> where([s], s.game == ^game)
    |> where_query(nil, platform)
  end

  def get_session!(%Scope{} = scope, id) do
    Session
    |> Scope.restrict(scope)
    |> Repo.get!(id)
  end

  def create_session(%Scope{} = scope, attrs \\ %{}) do
    result =
      %Session{}
      |> Session.changeset(attrs)
      |> Ecto.Changeset.put_change(:user_id, Scope.user_id(scope))
      |> Repo.insert()

    case result do
      {:ok, session} ->
        Events.broadcast("game_sessions", Scope.user_id(scope), :created, session)
        {:ok, session}

      {:error, changeset} ->
        {:error, changeset}
    end
  end

  def update_session(%Scope{} = scope, %Session{} = session, attrs) do
    Scope.assert_owner(session, scope)

    case session |> Session.changeset(attrs) |> Repo.update() do
      {:ok, updated} ->
        Events.broadcast("game_sessions", Scope.user_id(scope), :updated, updated)
        {:ok, updated}

      {:error, changeset} ->
        {:error, changeset}
    end
  end

  def delete_session(%Scope{} = scope, %Session{} = session) do
    Scope.assert_owner(session, scope)
    {:ok, deleted} = Repo.delete(session)
    Events.broadcast("game_sessions", Scope.user_id(scope), :deleted, deleted)
    {:ok, deleted}
  end

  def change_session(%Session{} = session, attrs \\ %{}) do
    Session.changeset(session, attrs)
  end

  def total_minutes(sessions),
    do: Enum.reduce(sessions, 0, fn s, acc -> acc + (s.duration_min || 0) end)

  def wins(sessions), do: Enum.count(sessions, &(&1.outcome == "win"))

  @doc "Play minutes for the week containing `date`, summed in SQL."
  def weekly_minutes(%Scope{} = scope, date \\ Date.utc_today()) do
    {_, _, start_dt, stop_dt} = Time.week_window(date)

    Session
    |> Scope.restrict(scope)
    |> where([s], s.session_at >= ^start_dt and s.session_at <= ^stop_dt)
    |> select([s], sum(coalesce(s.duration_min, 0)))
    |> Repo.one()
    |> case do
      nil -> 0
      minutes -> minutes
    end
  end

  @doc "Session count, minutes, and wins for a single day, in SQL."
  def day_stats(%Scope{} = scope, date \\ Date.utc_today()) do
    {start, stop} = Time.day_window(date)

    Session
    |> Scope.restrict(scope)
    |> where([s], s.session_at >= ^start and s.session_at <= ^stop)
    |> select([s], %{
      count: count(s.id),
      minutes: sum(coalesce(s.duration_min, 0)),
      wins: fragment("count(*) filter (where outcome = 'win')")
    })
    |> Repo.one()
    |> case do
      nil -> %{count: 0, minutes: 0, wins: 0}
      stats -> %{count: stats.count || 0, minutes: stats.minutes || 0, wins: stats.wins || 0}
    end
  end

  def games(%Scope{} = scope) do
    Session
    |> Scope.restrict(scope)
    |> select([s], s.game)
    |> distinct(true)
    |> Repo.all()
    |> Enum.sort()
  end
end
