defmodule LifeTrackerWeb.DashboardLive do
  use LifeTrackerWeb, :live_view

  alias LifeTracker.Dashboard
  alias LifeTracker.Events

  @impl true
  def mount(_params, _session, socket) do
    socket =
      socket
      |> assign(:current_path, "/")
      |> assign(:date, Date.utc_today())
      |> reload()

    if connected?(socket), do: Events.subscribe_all(socket.assigns.current_scope.user.id)

    {:ok, socket}
  end

  defp reload(socket) do
    overview = Dashboard.daily_overview(socket.assigns.current_scope, socket.assigns.date)

    socket
    |> assign(:overview, overview)
    |> assign(:date_label, Calendar.strftime(socket.assigns.date, "%a %d %b"))
  end

  @impl true
  def handle_info({:changed, _topic, _action, _item}, socket) do
    {:noreply, reload(socket)}
  end

  @impl true
  def handle_info({:reminder, _user_id, summary}, socket) do
    {:noreply, put_flash(socket, :info, summary.body)}
  end

  @impl true
  def handle_event("day", %{"value" => value}, socket) do
    date =
      case Integer.parse(value) do
        {offset, _} -> Date.add(Date.utc_today(), offset)
        :error -> Date.utc_today()
      end

    {:noreply, socket |> assign(:date, date) |> reload()}
  end

  defp value(%{value: value}), do: value
  defp value(nil), do: nil

  defp variant(percent) do
    cond do
      percent >= 100 -> "success"
      percent >= 60 -> nil
      true -> "warning"
    end
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_path={@current_path} current_scope={@current_scope}>
      <.header subtitle={@date_label}>Today</.header>

      <div class="lt-filter-bar" id="dashboard-days">
        <.chip
          label="Yesterday"
          active={@date == Date.add(Date.utc_today(), -1)}
          phx_click="day"
          value="-1"
        />
        <.chip label="Today" active={@date == Date.utc_today()} phx_click="day" value="0" />
        <.chip
          label="Tomorrow"
          active={@date == Date.add(Date.utc_today(), 1)}
          phx_click="day"
          value="1"
        />
      </div>

      <div class="lt-stat-grid">
        <.stat label="Calories" value={@overview.calories} detail="kcal" variant="accent" />
        <.stat label="Protein" value={@overview.protein_g} detail="g" variant="success" />
        <.stat label="Carbs" value={@overview.carbs_g} detail="g" />
        <.stat label="Fat" value={@overview.fat_g} detail="g" variant="warning" />
      </div>

      <div class="lt-stat-grid">
        <.stat label="Meals" value={@overview.meal_count} />
        <.stat
          label="Workouts"
          value={@overview.workout_count}
          detail={"#{@overview.workout_minutes} min"}
        />
        <.stat
          label="Week training"
          value={@overview.weekly_workout_minutes}
          detail="min"
          variant="success"
        />
        <.stat
          label="Meetings"
          value={@overview.meeting_count}
          detail={"#{@overview.meeting_minutes} min"}
        />
        <.stat
          label="Open projects"
          value={@overview.open_projects}
          detail="of #{@overview.project_count}"
        />
        <.stat label="Chores pending" value={@overview.chores_pending} variant="warning" />
        <.stat label="Chores overdue" value={@overview.chores_overdue} variant="danger" />
        <.stat label="Music this week" value={@overview.music_minutes} detail="min" />
        <.stat
          label="Gaming"
          value={@overview.gaming_minutes}
          detail={"min · #{@overview.gaming_wins} wins"}
        />
      </div>

      <div class="lt-card">
        <div class="lt-card__head">
          <h2 class="lt-card__title">Vitals</h2>
          <p class="lt-card__meta">Latest readings for {@date_label}</p>
        </div>
        <div class="lt-card__body">
          <div class="lt-stat-grid">
            <.stat label="Weight" value={value(@overview.vitals.weight) || "—"} detail="kg" />
            <.stat label="Resting HR" value={value(@overview.vitals.resting_hr) || "—"} detail="bpm" />
            <.stat
              label="Sleep"
              value={value(@overview.vitals.sleep_hours) || "—"}
              detail="h"
              variant="success"
            />
            <.stat label="Steps" value={value(@overview.vitals.steps) || "—"} variant="accent" />
          </div>
        </div>
      </div>

      <div class="lt-card">
        <div class="lt-card__head">
          <h2 class="lt-card__title">Diet goals</h2>
          <p class="lt-card__meta">{length(@overview.goals)} active</p>
        </div>
        <div class="lt-card__body">
          <div :if={@overview.goals == []} class="lt-empty-state">No active goals.</div>
          <div :for={progress <- @overview.goals} class="lt-meter">
            <div class="lt-row">
              <span class="lt-item__title">{progress.goal.name}</span>
              <span class="lt-item__sub">{progress.total} / {progress.target} {progress.goal.unit}</span>
            </div>
            <.progress percent={progress.percent} variant={variant(progress.percent)} />
          </div>
        </div>
      </div>

      <div class="lt-card">
        <div class="lt-card__head">
          <h2 class="lt-card__title">Quick log</h2>
        </div>
        <div class="lt-card__body">
          <div class="lt-row">
            <.link navigate={~p"/meals"} class="lt-btn lt-btn--primary">Meals</.link>
            <.link navigate={~p"/workouts"} class="lt-btn lt-btn--ghost">Workouts</.link>
            <.link navigate={~p"/vitals"} class="lt-btn lt-btn--ghost">Vitals</.link>
            <.link navigate={~p"/chores"} class="lt-btn lt-btn--ghost">Chores</.link>
            <.link navigate={~p"/office"} class="lt-btn lt-btn--ghost">Office</.link>
            <.link navigate={~p"/music"} class="lt-btn lt-btn--ghost">Music</.link>
          </div>
        </div>
      </div>
    </Layouts.app>
    """
  end
end
