defmodule LifeTrackerWeb.DietGoalsLive do
  use LifeTrackerWeb, :live_view

  alias LifeTracker.DietGoals
  alias LifeTracker.Events
  alias LifeTracker.DietGoals.Goal
  alias LifeTrackerWeb.FormParams

  @impl true
  def mount(_params, _session, socket) do
    socket =
      socket
      |> assign(:current_path, "/diet/goals")
      |> assign(:date, Date.utc_today())
      |> assign(:active_only, true)
      |> assign(:editing_id, nil)
      |> assign(:form, build_form(%{}))
      |> reload()

    if connected?(socket) do
      user_id = scope(socket).user.id
      Events.subscribe("diet_goals", user_id)
      # goal progress is derived from meals, so meal changes must refresh it
      Events.subscribe("meals", user_id)
    end

    {:ok, socket}
  end

  defp scope(socket), do: socket.assigns.current_scope

  defp reload(socket) do
    goals = DietGoals.list_goals(scope(socket), active: socket.assigns.active_only)

    progress =
      Enum.map(goals, fn goal -> DietGoals.progress(scope(socket), goal, socket.assigns.date) end)

    socket
    |> assign(:goals, goals)
    |> assign(:progress_by_id, Map.new(progress, &{&1.goal.id, &1}))
    |> assign(:met_count, Enum.count(progress, &(&1.percent >= 100)))
    |> stream(:goals, goals, reset: true)
  end

  @impl true
  def handle_event("filter", %{"value" => value}, socket) do
    active_only = value == "active"

    {:noreply, socket |> assign(:active_only, active_only) |> reload()}
  end

  @impl true
  def handle_event("new", _params, socket) do
    {:noreply, socket |> assign(:editing_id, "new") |> assign(:form, build_form(%{}))}
  end

  @impl true
  def handle_event("edit", %{"id" => id}, socket) do
    goal = DietGoals.get_goal!(scope(socket), id)

    {:noreply,
     socket
     |> assign(:editing_id, id)
     |> assign(:form, build_form(goal))
     |> stream_insert(:goals, goal)}
  end

  @impl true
  def handle_event("cancel", _params, socket) do
    {:noreply, socket |> assign(:editing_id, nil) |> assign(:form, build_form(%{}))}
  end

  @impl true
  def handle_event("validate", %{"goal" => params}, socket) do
    {:noreply, assign(socket, :form, build_form(FormParams.checkbox(params, "active")))}
  end

  @impl true
  def handle_event("save", %{"goal" => params}, socket) do
    params = FormParams.checkbox(params, "active")

    case socket.assigns.editing_id do
      id when id in [nil, "new"] ->
        case DietGoals.upsert_goal(scope(socket), params) do
          {:ok, goal} ->
            {:noreply, after_save(socket, goal, "Goal saved")}

          {:error, changeset} ->
            {:noreply,
             socket
             |> assign(:form, to_form(changeset))
             |> put_flash(:error, "Could not save goal")}
        end

      id ->
        goal = DietGoals.get_goal!(scope(socket), id)

        case DietGoals.update_goal(scope(socket), goal, params) do
          {:ok, updated} ->
            {:noreply, after_save(socket, updated, "Goal updated")}

          {:error, changeset} ->
            {:noreply,
             socket
             |> assign(:form, to_form(changeset))
             |> put_flash(:error, "Could not update goal")}
        end
    end
  end

  @impl true
  def handle_event("delete", %{"id" => id}, socket) do
    goal = DietGoals.get_goal!(scope(socket), id)

    case DietGoals.delete_goal(scope(socket), goal) do
      {:ok, _} ->
        {:noreply,
         socket |> stream_delete(:goals, goal) |> reload() |> put_flash(:info, "Goal deleted")}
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

  defp build_form(%Goal{} = record) do
    DietGoals.change_goal(record) |> to_form()
  end

  defp build_form(params) do
    %Goal{} |> Goal.changeset(params) |> to_form()
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_path={@current_path} current_scope={@current_scope}>
      <.header subtitle="Targets for calories and macros, daily or weekly">Diet Goals</.header>

      <div class="lt-stat-grid">
        <.stat label="Goals" value={length(@goals)} variant="accent" />
        <.stat label="On target" value={@met_count} variant="success" />
        <.stat label="Needs attention" value={length(@goals) - @met_count} variant="warning" />
      </div>

      <div class="lt-filter-bar" id="goal-filters">
        <.chip label="Active" active={@active_only} phx_click="filter" value="active" />
        <.chip label="All" active={!@active_only} phx_click="filter" value="all" />
      </div>

      <div :if={@editing_id != nil} class="lt-card lt-card--form" id="goal-editor">
        <.form for={@form} id="goal-form" phx-change="validate" phx-submit="save">
          <div class="lt-form-grid">
            <.input field={@form[:name]} type="text" label="Goal name" />
            <.input
              field={@form[:metric]}
              type="select"
              label="Metric"
              options={Enum.map(Goal.metrics(), &{titleize(&1), &1})}
            />
            <.input field={@form[:target]} type="number" label="Target" step="0.1" />
            <.input field={@form[:unit]} type="text" label="Unit" />
            <.input
              field={@form[:period]}
              type="select"
              label="Period"
              options={Enum.map(Goal.periods(), &{titleize(&1), &1})}
            />
            <.input field={@form[:start_date]} type="date" label="Start date" />
            <.input field={@form[:end_date]} type="date" label="End date" />
            <.input field={@form[:active]} type="checkbox" label="Active" />
          </div>
          <div class="lt-row">
            <.button type="submit" variant="primary">Save goal</.button>
            <.button variant="ghost" phx-click="cancel">Cancel</.button>
          </div>
        </.form>
      </div>

      <div class="lt-list" id="goal-items" phx-update="stream">
        <p id="goal-empty" class="lt-empty-state">No goals match this filter.</p>
        <div :for={{id, goal} <- @streams.goals} id={id} class="lt-item">
          <span class="lt-item__icon"><.icon name="target" /></span>
          <div class="lt-item__main">
            <p class="lt-item__title">{goal.name}</p>
            <p class="lt-item__sub">
              {titleize(goal.metric)} · {goal.target} {goal.unit} · {titleize(goal.period)}
            </p>
            <.progress
              percent={progress_percent(@progress_by_id, goal.id)}
              variant={progress_variant(progress_percent(@progress_by_id, goal.id))}
            />
          </div>
          <div class="lt-item__actions">
            <.button variant="ghost" size="sm" phx-click="edit" phx-value-id={goal.id}>Edit</.button>
            <.button
              variant="danger"
              size="sm"
              data-confirm="Delete this goal?"
              phx-click="delete"
              phx-value-id={goal.id}
            >
              <.icon name="trash" class="lt-btn__icon" />
            </.button>
          </div>
        </div>
      </div>

      <div class="lt-row">
        <.button variant="primary" phx-click="new"><.icon name="plus" class="lt-btn__icon" /> New goal</.button>
      </div>
    </Layouts.app>
    """
  end

  defp progress_percent(map, id) do
    case Map.get(map, id) do
      nil -> 0.0
      entry -> entry.percent
    end
  end

  defp progress_variant(percent) do
    cond do
      percent >= 100 -> "success"
      percent >= 60 -> "accent"
      true -> "warning"
    end
  end

  defp titleize(value) when is_binary(value),
    do: value |> String.replace("_", " ") |> String.capitalize()

  defp titleize(_value), do: ""
end
