defmodule LifeTracker.Office do
  import Ecto.Query, warn: false

  alias LifeTracker.Events
  alias LifeTracker.Office.Project
  alias LifeTracker.Repo
  alias LifeTracker.Scope

  def list_projects(%Scope{} = scope, opts \\ []) do
    status = Keyword.get(opts, :status)
    limit = Keyword.get(opts, :limit, 100)

    Project
    |> Scope.restrict(scope)
    |> where_query(status)
    |> order_by([p], asc: p.priority, asc: p.due_date)
    |> limit(^limit)
    |> Repo.all()
  end

  defp where_query(query, nil), do: query
  defp where_query(query, status), do: where(query, [p], p.status == ^status)

  def get_project!(%Scope{} = scope, id) do
    case Repo.get(Project, id) do
      nil -> raise "row does not belong to the current user"
      project -> Scope.assert_owner(project, scope) && project
    end
  end

  def create_project(%Scope{} = scope, attrs \\ %{}) do
    result =
      %Project{}
      |> Project.changeset(attrs)
      |> Ecto.Changeset.put_change(:user_id, Scope.user_id(scope))
      |> Repo.insert()

    case result do
      {:ok, project} ->
        Events.broadcast("projects", :created, project)
        {:ok, project}

      {:error, changeset} ->
        {:error, changeset}
    end
  end

  def update_project(%Scope{} = scope, %Project{} = project, attrs) do
    Scope.assert_owner(project, scope)

    case project |> Project.changeset(attrs) |> Repo.update() do
      {:ok, updated} ->
        Events.broadcast("projects", :updated, updated)
        {:ok, updated}

      {:error, changeset} ->
        {:error, changeset}
    end
  end

  def update_project_status(%Scope{} = scope, %Project{} = project, status) do
    update_project(scope, project, %{status: status})
  end

  def log_hours(%Scope{} = scope, %Project{} = project, hours) when is_number(hours) do
    update_project(scope, project, %{hours_logged: project.hours_logged + hours})
  end

  def delete_project(%Scope{} = scope, %Project{} = project) do
    Scope.assert_owner(project, scope)
    {:ok, deleted} = Repo.delete(project)
    Events.broadcast("projects", :deleted, deleted)
    {:ok, deleted}
  end

  def change_project(%Project{} = project, attrs \\ %{}) do
    Project.changeset(project, attrs)
  end

  def open_projects(projects), do: Enum.filter(projects, &(&1.status != "done"))

  @doc "Total project count, computed in SQL."
  def count_projects(%Scope{} = scope) do
    Project
    |> Scope.restrict(scope)
    |> select([p], count(p.id))
    |> Repo.one()
  end

  @doc "Open project count, computed in SQL."
  def open_count(%Scope{} = scope) do
    Project
    |> Scope.restrict(scope)
    |> where([p], p.status != "done")
    |> select([p], count(p.id))
    |> Repo.one()
  end

  @doc "Projects past their due date that are not done."
  def overdue_projects(%Scope{} = scope, today \\ Date.utc_today()) do
    Project
    |> Scope.restrict(scope)
    |> where([p], p.status != "done" and p.due_date < ^today)
    |> order_by([p], asc: p.due_date)
    |> Repo.all()
  end
end
