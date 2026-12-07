defmodule LifeTracker.Meetings do
  import Ecto.Query, warn: false

  alias LifeTracker.Events
  alias LifeTracker.Meetings.Meeting
  alias LifeTracker.Repo
  alias LifeTracker.Scope
  alias LifeTracker.Time

  def list_meetings(%Scope{} = scope, opts \\ []) do
    date = Keyword.get(opts, :date)
    status = Keyword.get(opts, :status)
    limit = Keyword.get(opts, :limit, 100)

    Meeting
    |> Scope.restrict(scope)
    |> where_query(date, status)
    |> order_by([m], desc: m.meeting_at)
    |> limit(^limit)
    |> Repo.all()
  end

  defp where_query(query, nil, nil), do: query

  defp where_query(query, nil, status) do
    where(query, [m], m.status == ^status)
  end

  defp where_query(query, date, status) do
    {start, stop} = Time.day_window(date)

    query
    |> where([m], m.meeting_at >= ^start and m.meeting_at <= ^stop)
    |> where_query(nil, status)
  end

  def upcoming_meetings(%Scope{} = scope, limit \\ 5) do
    now = DateTime.utc_now()

    Meeting
    |> Scope.restrict(scope)
    |> where([m], m.meeting_at >= ^now and m.status == "scheduled")
    |> order_by([m], asc: m.meeting_at)
    |> limit(^limit)
    |> Repo.all()
  end

  def get_meeting!(%Scope{} = scope, id) do
    case Repo.get(Meeting, id) do
      nil -> raise "row does not belong to the current user"
      meeting -> Scope.assert_owner(meeting, scope) && meeting
    end
  end

  def create_meeting(%Scope{} = scope, attrs \\ %{}) do
    result =
      %Meeting{}
      |> Meeting.changeset(attrs)
      |> Ecto.Changeset.put_change(:user_id, Scope.user_id(scope))
      |> Repo.insert()

    case result do
      {:ok, meeting} ->
        Events.broadcast("meetings", :created, meeting)
        {:ok, meeting}

      {:error, changeset} ->
        {:error, changeset}
    end
  end

  def update_meeting(%Scope{} = scope, %Meeting{} = meeting, attrs) do
    Scope.assert_owner(meeting, scope)

    case meeting |> Meeting.changeset(attrs) |> Repo.update() do
      {:ok, updated} ->
        Events.broadcast("meetings", :updated, updated)
        {:ok, updated}

      {:error, changeset} ->
        {:error, changeset}
    end
  end

  def mark_meeting(%Scope{} = scope, %Meeting{} = meeting, status) do
    update_meeting(scope, meeting, %{status: status})
  end

  def delete_meeting(%Scope{} = scope, %Meeting{} = meeting) do
    Scope.assert_owner(meeting, scope)
    {:ok, deleted} = Repo.delete(meeting)
    Events.broadcast("meetings", :deleted, deleted)
    {:ok, deleted}
  end

  def change_meeting(%Meeting{} = meeting, attrs \\ %{}) do
    Meeting.changeset(meeting, attrs)
  end

  def total_minutes(meetings), do: Enum.sum(Enum.map(meetings, & &1.duration_min))

  @doc "Meeting count and minutes for a single day, in SQL."
  def day_stats(%Scope{} = scope, date \\ Date.utc_today()) do
    {start, stop} = Time.day_window(date)

    Meeting
    |> Scope.restrict(scope)
    |> where([m], m.meeting_at >= ^start and m.meeting_at <= ^stop)
    |> select([m], %{count: count(m.id), minutes: sum(coalesce(m.duration_min, 0))})
    |> Repo.one()
    |> case do
      nil -> %{count: 0, minutes: 0}
      stats -> %{count: stats.count, minutes: stats.minutes || 0}
    end
  end

  @doc "Meeting minutes for a single day, summed in SQL."
  def minutes_for_day(%Scope{} = scope, date \\ Date.utc_today()) do
    {start, stop} = Time.day_window(date)

    Meeting
    |> Scope.restrict(scope)
    |> where([m], m.meeting_at >= ^start and m.meeting_at <= ^stop)
    |> select([m], sum(coalesce(m.duration_min, 0)))
    |> Repo.one()
    |> case do
      nil -> 0
      minutes -> minutes
    end
  end
end
