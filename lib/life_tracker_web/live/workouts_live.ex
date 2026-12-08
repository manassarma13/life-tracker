defmodule LifeTrackerWeb.WorkoutsLive do
  use LifeTrackerWeb, :live_view

  alias LifeTracker.Workouts
  alias LifeTracker.Events
  alias LifeTracker.Workouts.Workout

  @impl true
  def mount(_params, _session, socket) do
    socket =
      socket
      |> assign(:current_path, "/workouts")
      |> assign(:date, nil)
      |> assign(:discipline, nil)
      |> assign(:editing_id, nil)
      |> assign(:form, build_form(%{}))
      |> reload()

    if connected?(socket), do: Events.subscribe("workouts", scope(socket).user.id)

    {:ok, socket}
  end

  defp scope(socket), do: socket.assigns.current_scope

  defp reload(socket) do
    workouts =
      Workouts.list_workouts(scope(socket),
        date: socket.assigns.date,
        discipline: socket.assigns.discipline
      )

    socket
    |> assign(:count, length(workouts))
    |> assign(:minutes, Workouts.total_minutes(workouts))
    |> assign(:weekly_minutes, Workouts.weekly_minutes(scope(socket)))
    |> assign(:calories, Enum.sum(Enum.map(workouts, &(&1.calories_burned || 0))))
    |> stream(:workouts, workouts, reset: true)
  end

  @impl true
  def handle_event("filter", %{"value" => value}, socket) do
    discipline = if value == "", do: nil, else: value

    {:noreply, socket |> assign(:discipline, discipline) |> reload()}
  end

  @impl true
  def handle_event("range", %{"value" => value}, socket) do
    date = if value == "today", do: Date.utc_today(), else: nil

    {:noreply, socket |> assign(:date, date) |> reload()}
  end

  @impl true
  def handle_event("new", _params, socket) do
    {:noreply, socket |> assign(:editing_id, "new") |> assign(:form, build_form(%{}))}
  end

  @impl true
  def handle_event("edit", %{"id" => id}, socket) do
    workout = Workouts.get_workout!(scope(socket), id)

    {:noreply,
     socket
     |> assign(:editing_id, id)
     |> assign(:form, build_form(workout))
     |> stream_insert(:workouts, workout)}
  end

  @impl true
  def handle_event("cancel", _params, socket) do
    {:noreply, socket |> assign(:editing_id, nil) |> assign(:form, build_form(%{}))}
  end

  @impl true
  def handle_event("validate", %{"workout" => params}, socket) do
    {:noreply, assign(socket, :form, validate_form(params))}
  end

  @impl true
  def handle_event("save", %{"workout" => params}, socket) do
    case socket.assigns.editing_id do
      id when id in [nil, "new"] ->
        case Workouts.create_workout(scope(socket), params) do
          {:ok, workout} ->
            {:noreply, after_save(socket, workout, "Workout logged")}

          {:error, changeset} ->
            {:noreply,
             socket
             |> assign(:form, to_form(changeset, action: :validate))
             |> put_flash(:error, "Could not log workout")}
        end

      id ->
        workout = Workouts.get_workout!(scope(socket), id)

        case Workouts.update_workout(scope(socket), workout, params) do
          {:ok, updated} ->
            {:noreply, after_save(socket, updated, "Workout updated")}

          {:error, changeset} ->
            {:noreply,
             socket
             |> assign(:form, to_form(changeset, action: :validate))
             |> put_flash(:error, "Could not update workout")}
        end
    end
  end

  @impl true
  def handle_event("delete", %{"id" => id}, socket) do
    workout = Workouts.get_workout!(scope(socket), id)

    case Workouts.delete_workout(scope(socket), workout) do
      {:ok, _} ->
        {:noreply,
         socket
         |> stream_delete(:workouts, workout)
         |> reload()
         |> put_flash(:info, "Workout deleted")}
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

  defp build_form(%Workout{} = record) do
    Workouts.change_workout(record) |> to_form()
  end

  defp build_form(params) do
    %Workout{} |> Workout.changeset(params) |> to_form()
  end

  defp validate_form(params) do
    %Workout{} |> Workout.changeset(params) |> to_form(action: :validate)
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_path={@current_path} current_scope={@current_scope}>
      <.header subtitle="Sessions across strength, cardio, mobility and more">Workouts</.header>

      <div class="lt-stat-grid">
        <.stat label="Sessions" value={@count} variant="accent" />
        <.stat label="Minutes" value={@minutes} detail="this view" />
        <.stat label="This week" value={@weekly_minutes} detail="min" variant="success" />
        <.stat label="Burned" value={@calories} detail="kcal" variant="warning" />
      </div>

      <div class="lt-filter-bar" id="workout-filters">
        <.chip label="All days" active={is_nil(@date)} phx_click="range" value="all" />
        <.chip label="Today" active={!is_nil(@date)} phx_click="range" value="today" />
        <.chip label="All types" active={is_nil(@discipline)} phx_click="filter" value="" />
        <.chip
          :for={discipline <- Workout.disciplines()}
          label={titleize(discipline)}
          active={@discipline == discipline}
          phx_click="filter"
          value={discipline}
        />
      </div>

      <div :if={@editing_id != nil} class="lt-card lt-card--form" id="workout-editor">
        <.form for={@form} id="workout-form" phx-change="validate" phx-submit="save">
          <div class="lt-form-grid">
            <.input field={@form[:name]} type="text" label="Name" />
            <.input
              field={@form[:discipline]}
              type="select"
              label="Discipline"
              options={Enum.map(Workout.disciplines(), &{titleize(&1), &1})}
            />
            <.input field={@form[:duration_min]} type="number" label="Minutes" />
            <.input
              field={@form[:intensity]}
              type="select"
              label="Intensity"
              options={Enum.map(Workout.intensities(), &{titleize(&1), &1})}
            />
            <.input field={@form[:calories_burned]} type="number" label="Calories burned" />
            <.input field={@form[:muscle_group]} type="text" label="Muscle group" />
            <.input field={@form[:workout_at]} type="datetime-local" label="When" />
            <.input field={@form[:notes]} type="textarea" label="Notes" />
          </div>
          <div class="lt-row">
            <.button type="submit" variant="primary">Save workout</.button>
            <.button variant="ghost" phx-click="cancel">Cancel</.button>
          </div>
        </.form>
      </div>

      <div class="lt-list" id="workout-items" phx-update="stream">
        <p :if={@count == 0} id="workout-empty" class="lt-empty-state">
          No workouts match this filter.
        </p>
        <div :for={{id, workout} <- @streams.workouts} id={id} class="lt-item">
          <span class="lt-item__icon"><.icon name="dumbbell" /></span>
          <div class="lt-item__main">
            <p class="lt-item__title">{workout.name}</p>
            <p class="lt-item__sub">
              {titleize(workout.discipline)} · {workout.duration_min} min · {titleize(
                workout.intensity
              )}
            </p>
          </div>
          <div class="lt-item__actions">
            <.button variant="ghost" size="sm" phx-click="edit" phx-value-id={workout.id}>Edit</.button>
            <.button
              variant="danger"
              size="sm"
              data-confirm="Delete this workout?"
              phx-click="delete"
              phx-value-id={workout.id}
            >
              <.icon name="trash" class="lt-btn__icon" />
            </.button>
          </div>
        </div>
      </div>

      <div class="lt-row">
        <.button variant="primary" phx-click="new"><.icon name="plus" class="lt-btn__icon" />
        Log workout</.button>
      </div>
    </Layouts.app>
    """
  end

  defp titleize(value) when is_binary(value),
    do: value |> String.replace("_", " ") |> String.capitalize()

  defp titleize(_value), do: ""
end
