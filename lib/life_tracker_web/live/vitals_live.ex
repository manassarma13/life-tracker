defmodule LifeTrackerWeb.VitalsLive do
  use LifeTrackerWeb, :live_view

  alias LifeTracker.Vitals
  alias LifeTracker.Events
  alias LifeTracker.Vitals.Vital

  @impl true
  def mount(_params, _session, socket) do
    socket =
      socket
      |> assign(:current_path, "/vitals")
      |> assign(:metric, "weight")
      |> assign(:editing_id, nil)
      |> assign(:form, build_form(%{}))
      |> reload()

    if connected?(socket), do: Events.subscribe("vitals", scope(socket).user.id)

    {:ok, socket}
  end

  defp scope(socket), do: socket.assigns.current_scope

  defp reload(socket) do
    metric = socket.assigns.metric
    readings = Vitals.list_vitals(scope(socket), metric: metric, limit: 60)
    series = Vitals.series(scope(socket), metric)
    latest = Vitals.latest_reading(scope(socket), metric)

    socket
    |> assign(:latest, latest)
    |> assign(:unit, Vital.default_unit(metric))
    |> assign(:count, length(readings))
    |> assign(:spark, spark_points(series))
    |> assign(:average, average(series))
    |> stream(:vitals, readings, reset: true)
  end

  @impl true
  def handle_event("filter", %{"value" => value}, socket) do
    {:noreply, socket |> assign(:metric, value) |> reload()}
  end

  @impl true
  def handle_event("new", _params, socket) do
    {:noreply,
     socket
     |> assign(:editing_id, "new")
     |> assign(:form, build_form(%{"metric" => socket.assigns.metric}))}
  end

  @impl true
  def handle_event("edit", %{"id" => id}, socket) do
    vital = Vitals.get_vital!(scope(socket), id)

    {:noreply,
     socket
     |> assign(:editing_id, id)
     |> assign(:form, build_form(vital))
     |> stream_insert(:vitals, vital)}
  end

  @impl true
  def handle_event("cancel", _params, socket) do
    {:noreply, socket |> assign(:editing_id, nil) |> assign(:form, build_form(%{}))}
  end

  @impl true
  def handle_event("validate", %{"vital" => params}, socket) do
    {:noreply, assign(socket, :form, build_form(params))}
  end

  @impl true
  def handle_event("save", %{"vital" => params}, socket) do
    case socket.assigns.editing_id do
      id when id in [nil, "new"] ->
        case Vitals.create_vital(scope(socket), params) do
          {:ok, vital} ->
            {:noreply, after_save(socket, vital, "Reading logged")}

          {:error, changeset} ->
            {:noreply,
             socket
             |> assign(:form, to_form(changeset))
             |> put_flash(:error, "Could not log reading")}
        end

      id ->
        vital = Vitals.get_vital!(scope(socket), id)

        case Vitals.update_vital(scope(socket), vital, params) do
          {:ok, updated} ->
            {:noreply, after_save(socket, updated, "Reading updated")}

          {:error, changeset} ->
            {:noreply,
             socket
             |> assign(:form, to_form(changeset))
             |> put_flash(:error, "Could not update reading")}
        end
    end
  end

  @impl true
  def handle_event("delete", %{"id" => id}, socket) do
    vital = Vitals.get_vital!(scope(socket), id)

    case Vitals.delete_vital(scope(socket), vital) do
      {:ok, _} ->
        {:noreply,
         socket
         |> stream_delete(:vitals, vital)
         |> reload()
         |> put_flash(:info, "Reading deleted")}
    end
  end

  defp after_save(socket, item, message) do
    metric = socket.assigns.metric

    socket
    |> assign(:editing_id, nil)
    |> assign(:form, build_form(%{}))
    |> assign(:metric, Map.get(item, :metric) || metric)
    |> reload()
    |> put_flash(:info, message)
  end

  @impl true
  def handle_info({:changed, _topic, _action, _item}, socket) do
    {:noreply, reload(socket)}
  end

  defp build_form(%Vital{} = record) do
    Vitals.change_vital(record) |> to_form()
  end

  defp build_form(params) do
    %Vital{} |> Vital.changeset(params) |> to_form(action: :validate)
  end

  defp format_value(value) when is_float(value) do
    :erlang.float_to_binary(value, decimals: 1)
  end

  defp format_value(value), do: to_string(value)

  defp average([]), do: nil

  defp average(series) do
    total = series |> Enum.map(& &1.value) |> Enum.sum()
    Float.round(total / length(series), 1)
  end

  defp spark_points([]), do: nil

  defp spark_points(series) do
    values = Enum.map(series, & &1.value)
    max = Enum.max(values)
    min = Enum.min(values)
    span = max - min
    count = length(values)

    points =
      Enum.map(Enum.with_index(values), fn {value, index} ->
        x = if count == 1, do: 50.0, else: index / (count - 1) * 100
        y = if span == 0, do: 20.0, else: 36 - (value - min) / span * 32

        "#{Float.round(x, 1)},#{Float.round(y, 1)}"
      end)

    %{
      line: Enum.join(points, " "),
      area: "0,40 #{Enum.join(points, " ")} 100,40",
      last: List.last(points)
    }
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_path={@current_path} current_scope={@current_scope}>
      <.header subtitle="Body metrics, tracked daily">Vitals</.header>

      <div class="lt-filter-bar" id="vital-filters">
        <.chip
          :for={metric <- Vital.metrics()}
          label={titleize(metric)}
          active={@metric == metric}
          phx_click="filter"
          value={metric}
        />
      </div>

      <div class="lt-card">
        <div class="lt-card__head">
          <h2 class="lt-card__title">{titleize(@metric)}</h2>
          <p class="lt-card__meta">{@count} readings · last 14 days</p>
        </div>
        <div class="lt-card__body">
          <div class="lt-stat-grid">
            <.stat
              label="Today"
              value={if @latest, do: format_value(@latest.value), else: "—"}
              detail={@unit}
              variant="accent"
            />
            <.stat
              label="14-day average"
              value={if @average, do: format_value(@average), else: "—"}
              detail={@unit}
            />
          </div>

          <div :if={@spark} class="lt-spark">
            <svg viewBox="0 0 100 40" preserveAspectRatio="none" aria-hidden="true">
              <polygon class="lt-spark__area" points={@spark.area} />
              <polyline class="lt-spark__line" points={@spark.line} />
              <circle
                class="lt-spark__dot"
                cx={String.split(@spark.last, ",") |> hd()}
                cy={String.split(@spark.last, ",") |> List.last()}
                r="2.5"
              />
            </svg>
          </div>
          <p :if={!@spark} class="lt-empty-state">No readings for this metric yet.</p>
        </div>
      </div>

      <div :if={@editing_id != nil} class="lt-card lt-card--form" id="vital-editor">
        <.form for={@form} id="vital-form" phx-change="validate" phx-submit="save">
          <div class="lt-form-grid">
            <.input
              field={@form[:metric]}
              type="select"
              label="Metric"
              options={Enum.map(Vital.metrics(), &{titleize(&1), &1})}
            />
            <.input field={@form[:value]} type="number" label="Value" step="0.1" />
            <.input field={@form[:unit]} type="text" label="Unit" />
            <.input field={@form[:taken_at]} type="datetime-local" label="When" />
            <.input field={@form[:notes]} type="textarea" label="Notes" />
          </div>
          <div class="lt-row">
            <.button type="submit" variant="primary">Save reading</.button>
            <.button variant="ghost" phx-click="cancel">Cancel</.button>
          </div>
        </.form>
      </div>

      <div class="lt-list" id="vital-items" phx-update="stream">
        <p :if={@count == 0} id="vital-empty" class="lt-empty-state">
          No readings match this metric.
        </p>
        <div :for={{id, vital} <- @streams.vitals} id={id} class="lt-item">
          <span class="lt-item__icon"><.icon name="pulse" /></span>
          <div class="lt-item__main">
            <p class="lt-item__title">{format_value(vital.value)} {vital.unit}</p>
            <p class="lt-item__sub">
              {titleize(vital.metric)} · {Calendar.strftime(vital.taken_at, "%b %d, %H:%M")}
            </p>
          </div>
          <div class="lt-item__actions">
            <.button variant="ghost" size="sm" phx-click="edit" phx-value-id={vital.id}>Edit</.button>
            <.button
              variant="danger"
              size="sm"
              data-confirm="Delete this reading?"
              phx-click="delete"
              phx-value-id={vital.id}
            >
              <.icon name="trash" class="lt-btn__icon" />
            </.button>
          </div>
        </div>
      </div>

      <div class="lt-row">
        <.button variant="primary" phx-click="new"><.icon name="plus" class="lt-btn__icon" />
        Log reading</.button>
      </div>
    </Layouts.app>
    """
  end

  defp titleize(value) when is_binary(value),
    do: value |> String.replace("_", " ") |> String.capitalize()

  defp titleize(_value), do: ""
end
