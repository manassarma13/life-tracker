defmodule LifeTrackerWeb.MealsLive do
  use LifeTrackerWeb, :live_view

  alias LifeTracker.Meals
  alias LifeTracker.Events
  alias LifeTracker.Meals.Meal

  @impl true
  def mount(_params, _session, socket) do
    socket =
      socket
      |> assign(:current_path, "/meals")
      |> assign(:date, Date.utc_today())
      |> assign(:meal_type, nil)
      |> assign(:editing_id, nil)
      |> assign(:form, build_form(%{}))
      |> reload()

    if connected?(socket), do: Events.subscribe("meals")

    {:ok, socket}
  end

  defp scope(socket), do: socket.assigns.current_scope

  defp reload(socket) do
    meals =
      Meals.list_meals(scope(socket), date: date(socket), meal_type: socket.assigns.meal_type)

    macros = macros_for(socket)

    socket
    |> assign(:count, length(meals))
    |> assign(:macros, macros)
    |> stream(:meals, meals, reset: true)
  end

  defp date(socket), do: socket.assigns.date

  defp macros_for(socket) do
    case socket.assigns.date do
      nil -> %{calories: 0, protein_g: 0.0, carbs_g: 0.0, fat_g: 0.0}
      date -> Meals.macronutrients(scope(socket), date)
    end
  end

  @impl true
  def handle_event("filter", %{"value" => value}, socket) do
    meal_type = if value == "", do: nil, else: value

    {:noreply, socket |> assign(:meal_type, meal_type) |> reload()}
  end

  @impl true
  def handle_event("range", %{"value" => value}, socket) do
    date = if value == "all", do: nil, else: Date.utc_today()

    {:noreply, socket |> assign(:date, date) |> reload()}
  end

  @impl true
  def handle_event("new", _params, socket) do
    {:noreply, socket |> assign(:editing_id, "new") |> assign(:form, build_form(%{}))}
  end

  @impl true
  def handle_event("edit", %{"id" => id}, socket) do
    meal = Meals.get_meal!(scope(socket), id)

    {:noreply,
     socket
     |> assign(:editing_id, id)
     |> assign(:form, build_form(meal))
     |> stream_insert(:meals, meal)}
  end

  @impl true
  def handle_event("cancel", _params, socket) do
    {:noreply, socket |> assign(:editing_id, nil) |> assign(:form, build_form(%{}))}
  end

  @impl true
  def handle_event("validate", %{"meal" => params}, socket) do
    {:noreply, assign(socket, :form, build_form(params))}
  end

  @impl true
  def handle_event("save", %{"meal" => params}, socket) do
    case socket.assigns.editing_id do
      nil ->
        case Meals.create_meal(scope(socket), params) do
          {:ok, meal} ->
            {:noreply, after_save(socket, meal, "Meal logged")}

          {:error, form} ->
            {:noreply, socket |> assign(:form, form) |> put_flash(:error, "Could not log meal")}
        end

      id ->
        meal = Meals.get_meal!(scope(socket), id)

        case Meals.update_meal(scope(socket), meal, params) do
          {:ok, updated} ->
            {:noreply, after_save(socket, updated, "Meal updated")}

          {:error, form} ->
            {:noreply,
             socket |> assign(:form, form) |> put_flash(:error, "Could not update meal")}
        end
    end
  end

  @impl true
  def handle_event("delete", %{"id" => id}, socket) do
    meal = Meals.get_meal!(scope(socket), id)

    case Meals.delete_meal(scope(socket), meal) do
      {:ok, _} ->
        {:noreply,
         socket |> stream_delete(:meals, meal) |> reload() |> put_flash(:info, "Meal deleted")}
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

  defp build_form(params) do
    %Meal{}
    |> Meal.changeset(params)
    |> to_form()
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_path={@current_path} current_scope={@current_scope}>
      <.header subtitle="What you ate, logged by meal slot">Meals</.header>

      <div class="lt-stat-grid">
        <.stat label="Meals" value={@count} variant="accent" />
        <.stat label="Calories" value={@macros.calories} detail="kcal" />
        <.stat label="Protein" value={round1(@macros.protein_g)} detail="g" />
        <.stat label="Carbs" value={round1(@macros.carbs_g)} detail="g" />
      </div>

      <div class="lt-filter-bar" id="meal-filters">
        <.chip label="Today" active={!is_nil(@date)} phx_click="range" value="today" />
        <.chip label="All days" active={is_nil(@date)} phx_click="range" value="all" />
        <.chip label="All meals" active={is_nil(@meal_type)} phx_click="filter" value="" />
        <.chip
          :for={type <- Meal.meal_types()}
          label={titleize(type)}
          active={@meal_type == type}
          phx_click="filter"
          value={type}
        />
      </div>

      <div :if={@editing_id != nil} class="lt-card lt-card--form" id="meal-editor">
        <.form for={@form} id="meal-form" phx-change="validate" phx-submit="save">
          <div class="lt-form-grid">
            <.input field={@form[:name]} type="text" label="Name" />
            <.input field={@form[:food]} type="text" label="Food" />
            <.input
              field={@form[:meal_type]}
              type="select"
              label="Meal"
              options={Enum.map(Meal.meal_types(), &{titleize(&1), &1})}
            />
            <.input field={@form[:calories]} type="number" label="Calories" />
            <.input field={@form[:protein_g]} type="number" label="Protein (g)" step="0.1" />
            <.input field={@form[:carbs_g]} type="number" label="Carbs (g)" step="0.1" />
            <.input field={@form[:fat_g]} type="number" label="Fat (g)" step="0.1" />
            <.input field={@form[:eaten_at]} type="datetime-local" label="When" />
            <.input field={@form[:notes]} type="textarea" label="Notes" />
          </div>
          <div class="lt-row">
            <.button type="submit" variant="primary">Save meal</.button>
            <.button variant="ghost" phx-click="cancel">Cancel</.button>
          </div>
        </.form>
      </div>

      <div class="lt-list" id="meal-items" phx-update="stream">
        <p class="lt-empty-state">No meals logged for this filter.</p>
        <div :for={{id, meal} <- @streams.meals} id={id} class="lt-item">
          <span class="lt-item__icon"><.icon name="utensils" /></span>
          <div class="lt-item__main">
            <p class="lt-item__title">{meal.name}</p>
            <p class="lt-item__sub">
              {titleize(meal.meal_type)} · {meal.calories || 0} kcal · {round1(meal.protein_g)}g protein
            </p>
          </div>
          <div class="lt-item__actions">
            <.button variant="ghost" size="sm" phx-click="edit" phx-value-id={meal.id}>Edit</.button>
            <.button
              variant="danger"
              size="sm"
              data-confirm="Delete this meal?"
              phx-click="delete"
              phx-value-id={meal.id}
            >
              <.icon name="trash" class="lt-btn__icon" />
            </.button>
          </div>
        </div>
      </div>

      <div class="lt-row">
        <.button variant="primary" phx-click="new"><.icon name="plus" class="lt-btn__icon" /> Log meal</.button>
      </div>
    </Layouts.app>
    """
  end

  defp round1(value) when is_number(value), do: Float.round(value * 1.0, 1)

  defp titleize(value), do: value |> String.replace("_", " ") |> String.capitalize()
end
