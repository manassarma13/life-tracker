defmodule LifeTrackerWeb.OfficeLive do
  use LifeTrackerWeb, :live_view

  alias LifeTracker.Office
  alias LifeTracker.Events
  alias LifeTracker.Office.Project

  @impl true
  def mount(_params, _session, socket) do
    socket =
      socket
      |> assign(:current_path, "/office")
      |> assign(:status, nil)
      |> assign(:editing_id, nil)
      |> assign(:form, build_form(%{}))
      |> reload()

    if connected?(socket), do: Events.subscribe("projects", scope(socket).user.id)

    {:ok, socket}
  end

  defp scope(socket), do: socket.assigns.current_scope

  defp reload(socket) do
    projects = Office.list_projects(scope(socket), status: socket.assigns.status)

    socket
    |> assign(:count, length(projects))
    |> assign(:open, Office.open_projects(projects) |> length())
    |> assign(:hours, projects |> Enum.map(&(&1.hours_logged || 0)) |> Enum.sum())
    |> assign(:overdue, projects |> Enum.filter(&Project.overdue?/1) |> length())
    |> stream(:projects, projects, reset: true)
  end

  @impl true
  def handle_event("filter", %{"value" => value}, socket) do
    status = if value == "", do: nil, else: value

    {:noreply, socket |> assign(:status, status) |> reload()}
  end

  @impl true
  def handle_event("status", %{"id" => id, "value" => value}, socket) do
    project = Office.get_project!(scope(socket), id)

    case Office.update_project_status(scope(socket), project, value) do
      {:ok, updated} ->
        {:noreply,
         socket
         |> stream_insert(:projects, updated)
         |> reload()
         |> put_flash(:info, "Status set to #{value}")}
    end
  end

  @impl true
  def handle_event("log-hours", %{"id" => id, "hours" => hours}, socket) do
    project = Office.get_project!(scope(socket), id)

    case Office.log_hours(scope(socket), project, parse_hours(hours)) do
      {:ok, updated} ->
        {:noreply,
         socket
         |> stream_insert(:projects, updated)
         |> reload()
         |> put_flash(:info, "Hours logged")}
    end
  end

  @impl true
  def handle_event("new", _params, socket) do
    {:noreply, socket |> assign(:editing_id, "new") |> assign(:form, build_form(%{}))}
  end

  @impl true
  def handle_event("edit", %{"id" => id}, socket) do
    project = Office.get_project!(scope(socket), id)

    {:noreply,
     socket
     |> assign(:editing_id, id)
     |> assign(:form, build_form(project))
     |> stream_insert(:projects, project)}
  end

  @impl true
  def handle_event("cancel", _params, socket) do
    {:noreply, socket |> assign(:editing_id, nil) |> assign(:form, build_form(%{}))}
  end

  @impl true
  def handle_event("validate", %{"project" => params}, socket) do
    {:noreply, assign(socket, :form, build_form(params))}
  end

  @impl true
  def handle_event("save", %{"project" => params}, socket) do
    case socket.assigns.editing_id do
      id when id in [nil, "new"] ->
        case Office.create_project(scope(socket), params) do
          {:ok, project} ->
            {:noreply, after_save(socket, project, "Project created")}

          {:error, changeset} ->
            {:noreply,
             socket
             |> assign(:form, to_form(changeset))
             |> put_flash(:error, "Could not create project")}
        end

      id ->
        project = Office.get_project!(scope(socket), id)

        case Office.update_project(scope(socket), project, params) do
          {:ok, updated} ->
            {:noreply, after_save(socket, updated, "Project updated")}

          {:error, changeset} ->
            {:noreply,
             socket
             |> assign(:form, to_form(changeset))
             |> put_flash(:error, "Could not update project")}
        end
    end
  end

  @impl true
  def handle_event("delete", %{"id" => id}, socket) do
    project = Office.get_project!(scope(socket), id)

    case Office.delete_project(scope(socket), project) do
      {:ok, _} ->
        {:noreply,
         socket
         |> stream_delete(:projects, project)
         |> reload()
         |> put_flash(:info, "Project deleted")}
    end
  end

  defp after_save(socket, _item, message) do
    socket
    |> assign(:editing_id, nil)
    |> assign(:form, build_form(%{}))
    |> reload()
    |> put_flash(:info, message)
  end

  @impl true
  def handle_info({:changed, _topic, _action, _item}, socket) do
    {:noreply, reload(socket)}
  end

  defp build_form(%Project{} = record) do
    Office.change_project(record) |> to_form()
  end

  defp build_form(params) do
    %Project{} |> Project.changeset(params) |> to_form()
  end

  defp parse_hours(hours) do
    case Float.parse(to_string(hours)) do
      {value, _} -> value
      :error -> 0.0
    end
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_path={@current_path} current_scope={@current_scope}>
      <.header subtitle="Projects, priorities, and logged hours">Office</.header>

      <div class="lt-stat-grid">
        <.stat label="Projects" value={@count} variant="accent" />
        <.stat label="Open" value={@open} detail="not done" />
        <.stat label="Hours" value={@hours} detail="logged" variant="success" />
        <.stat label="Overdue" value={@overdue} variant="warning" />
      </div>

      <div class="lt-filter-bar" id="project-filters">
        <.chip label="All" active={is_nil(@status)} phx_click="filter" value="" />
        <.chip
          :for={status <- Project.statuses()}
          label={titleize(status)}
          active={@status == status}
          phx_click="filter"
          value={status}
        />
      </div>

      <div :if={@editing_id != nil} class="lt-card lt-card--form" id="project-editor">
        <.form for={@form} id="project-form" phx-change="validate" phx-submit="save">
          <div class="lt-form-grid">
            <.input field={@form[:name]} type="text" label="Name" />
            <.input
              field={@form[:status]}
              type="select"
              label="Status"
              options={Enum.map(Project.statuses(), &{titleize(&1), &1})}
            />
            <.input
              field={@form[:priority]}
              type="select"
              label="Priority"
              options={Enum.map(Project.priorities(), &{titleize(&1), &1})}
            />
            <.input field={@form[:due_date]} type="date" label="Due date" />
            <.input field={@form[:hours_logged]} type="number" label="Hours logged" step="0.5" />
            <.input field={@form[:description]} type="textarea" label="Description" />
          </div>
          <div class="lt-row">
            <.button type="submit" variant="primary">Save project</.button>
            <.button variant="ghost" phx-click="cancel">Cancel</.button>
          </div>
        </.form>
      </div>

      <div class="lt-list" id="project-items" phx-update="stream">
        <p id="project-empty" class="lt-empty-state">No projects match this filter.</p>
        <div :for={{id, project} <- @streams.projects} id={id} class="lt-card">
          <div class="lt-card__head">
            <h2 class="lt-card__title">{project.name}</h2>
            <p class="lt-card__meta">
              {titleize(project.priority)} · {project.hours_logged}h
              <%= if Project.overdue?(project) do %>
                <span class="lt-badge lt-badge--warning">Overdue</span>
              <% end %>
            </p>
          </div>
          <div class="lt-card__body">
            <p :if={project.description} class="lt-item__sub">{project.description}</p>
            <p :if={project.due_date} class="lt-item__sub">
              Due {Calendar.strftime(project.due_date, "%b %d")}
            </p>

            <div class="lt-row">
              <span :if={project.status == "done"} class="lt-badge lt-badge--success">Done</span>
              <.button
                :for={status <- Project.statuses()}
                variant="ghost"
                size="sm"
                phx-click="status"
                phx-value-id={project.id}
                phx-value-value={status}
              >
                {titleize(status)}
              </.button>
              <.button
                variant="ghost"
                size="sm"
                phx-click="log-hours"
                phx-value-id={project.id}
                phx-value-hours="1"
              >
                +1h
              </.button>
              <.button variant="ghost" size="sm" phx-click="edit" phx-value-id={project.id}>Edit</.button>
              <.button
                variant="danger"
                size="sm"
                data-confirm="Delete this project?"
                phx-click="delete"
                phx-value-id={project.id}
              >
                <.icon name="trash" class="lt-btn__icon" />
              </.button>
            </div>
          </div>
        </div>
      </div>

      <div class="lt-row">
        <.button variant="primary" phx-click="new"><.icon name="plus" class="lt-btn__icon" />
        New project</.button>
      </div>
    </Layouts.app>
    """
  end

  defp titleize(value) when is_binary(value),
    do: value |> String.replace("_", " ") |> String.capitalize()

  defp titleize(_value), do: ""
end
