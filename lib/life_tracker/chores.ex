defmodule LifeTracker.Chores do
  import Ecto.Query, warn: false

  alias LifeTracker.Chores.Chore
  alias LifeTracker.Events
  alias LifeTracker.Repo
  alias LifeTracker.Scope

  def list_chores(%Scope{} = scope, opts \\ []) do
    area = Keyword.get(opts, :area)
    status = Keyword.get(opts, :status)
    limit = Keyword.get(opts, :limit, 100)

    Chore
    |> Scope.restrict(scope)
    |> where_query(area, status)
    |> order_by([c], asc: c.due_at, asc: c.title)
    |> limit(^limit)
    |> Repo.all()
  end

  defp where_query(query, nil, nil), do: query

  defp where_query(query, nil, status) do
    where(query, [c], c.status == ^status)
  end

  defp where_query(query, area, nil) do
    where(query, [c], c.area == ^area)
  end

  defp where_query(query, area, status) do
    query
    |> where([c], c.area == ^area)
    |> where_query(nil, status)
  end

  def areas(%Scope{} = scope) do
    Chore
    |> Scope.restrict(scope)
    |> select([c], c.area)
    |> distinct(true)
    |> Repo.all()
    |> Enum.reject(&is_nil/1)
    |> Enum.sort()
  end

  def get_chore!(%Scope{} = scope, id) do
    Chore
    |> Scope.restrict(scope)
    |> Repo.get!(id)
  end

  def create_chore(%Scope{} = scope, attrs \\ %{}) do
    result =
      %Chore{}
      |> Chore.changeset(attrs)
      |> Ecto.Changeset.put_change(:user_id, Scope.user_id(scope))
      |> Repo.insert()

    case result do
      {:ok, chore} ->
        Events.broadcast("chores", Scope.user_id(scope), :created, chore)
        {:ok, chore}

      {:error, changeset} ->
        {:error, changeset}
    end
  end

  def update_chore(%Scope{} = scope, %Chore{} = chore, attrs) do
    Scope.assert_owner(chore, scope)

    case chore |> Chore.changeset(attrs) |> Repo.update() do
      {:ok, updated} ->
        Events.broadcast("chores", Scope.user_id(scope), :updated, updated)
        {:ok, updated}

      {:error, changeset} ->
        {:error, changeset}
    end
  end

  def complete_chore(%Scope{} = scope, %Chore{} = chore, now \\ DateTime.utc_now()) do
    due = if chore.recurring, do: Chore.next_due(now, chore.frequency), else: nil

    update_chore(scope, chore, %{status: "done", last_done_at: now, due_at: due})
  end

  def reopen_chore(%Scope{} = scope, %Chore{} = chore, now \\ DateTime.utc_now()) do
    update_chore(scope, chore, %{status: "pending", due_at: Chore.next_due(now, chore.frequency)})
  end

  def delete_chore(%Scope{} = scope, %Chore{} = chore) do
    Scope.assert_owner(chore, scope)
    {:ok, deleted} = Repo.delete(chore)
    Events.broadcast("chores", Scope.user_id(scope), :deleted, deleted)
    {:ok, deleted}
  end

  def change_chore(%Chore{} = chore, attrs \\ %{}) do
    Chore.changeset(chore, attrs)
  end

  def overdue_chores(chores), do: Enum.filter(chores, &Chore.overdue?/1)

  @doc "Pending chore count, computed in SQL."
  def pending_count(%Scope{} = scope) do
    Chore
    |> Scope.restrict(scope)
    |> where([c], c.status == "pending")
    |> select([c], count(c.id))
    |> Repo.one()
  end

  @doc "Count of overdue pending chores, computed in SQL."
  def overdue_count(%Scope{} = scope, now \\ DateTime.utc_now()) do
    Chore
    |> Scope.restrict(scope)
    |> where([c], c.status == "pending" and c.due_at < ^now)
    |> select([c], count(c.id))
    |> Repo.one()
  end

  @doc "Total minutes of pending chores, summed in SQL."
  def pending_minutes(%Scope{} = scope) do
    Chore
    |> Scope.restrict(scope)
    |> where([c], c.status == "pending")
    |> select([c], sum(coalesce(c.duration_min, 0)))
    |> Repo.one()
    |> case do
      nil -> 0
      minutes -> minutes
    end
  end
end
