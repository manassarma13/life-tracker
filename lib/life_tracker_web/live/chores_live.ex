defmodule LifeTrackerWeb.ChoresLive do
  use LifeTrackerWeb, :live_view

  alias LifeTracker.Chores
  alias LifeTracker.Events
  alias LifeTracker.Chores.Chore
  alias LifeTrackerWeb.FormParams

  @impl true
  def mount(_params, _session, socket) do
    socket =
      socket
      |> assign(:current_path, "/chores")
      |> assign(:area, nil)
      |> assign(:status, nil)
      |> assign(:editing_id, nil)
      |> assign(:form, build_form(%{}))
      |> reload()

    if connected?(socket), do: Events.subscribe("chores", scope(socket).user.id)

    {:ok, socket}
  end

  defp scope(socket), do: socket.assigns.current_scope

  defp reload(socket) do
    chores =
      Chores.list_chores(scope(socket), area: socket.assigns.area, status: socket.assigns.status)

    socket
    |> assign(:areas, Chores.areas(scope(socket)))
    |> assign(:count, length(chores))
    |> assign(:overdue, Chores.overdue_count(scope(socket)))
    |> assign(:minutes, Chores.pending_minutes(scope(socket)))
    |> stream(:chores, chores, reset: true)
  end

  @impl true
  def handle_event("filter", %{"value" => value}, socket) do
    status = if value == "", do: nil, else: value

    {:noreply, socket |> assign(:status, status) |> reload()}
  end

  @impl true
  def handle_event("area", %{"value" => value}, socket) do
    area = if value == "", do: nil, else: value

    {:noreply, socket |> assign(:area, area) |> reload()}
  end

  @impl true
  def handle_event("complete", %{"id" => id}, socket) do
    chore = Chores.get_chore!(scope(socket), id)

    case Chores.complete_chore(scope(socket), chore) do
      {:ok, updated} ->
        {:noreply,
         socket |> stream_insert(:chores, updated) |> reload() |> put_flash(:info, "Chore done")}
    end
  end

  @impl true
  def handle_event("reopen", %{"id" => id}, socket) do
    chore = Chores.get_chore!(scope(socket), id)

    case Chores.reopen_chore(scope(socket), chore) do
      {:ok, updated} ->
        {:noreply,
         socket
         |> stream_insert(:chores, updated)
         |> reload()
         |> put_flash(:info, "Chore reopened")}
    end
  end

  @impl true
  def handle_event("new", _params, socket) do
    {:noreply, socket |> assign(:editing_id, "new") |> assign(:form, build_form(%{}))}
  end

  @impl true
  def handle_event("edit", %{"id" => id}, socket) do
    chore = Chores.get_chore!(scope(socket), id)

    {:noreply,
     socket
     |> assign(:editing_id, id)
     |> assign(:form, build_form(chore))
     |> stream_insert(:chores, chore)}
  end

  @impl true
  def handle_event("cancel", _params, socket) do
    {:noreply, socket |> assign(:editing_id, nil) |> assign(:form, build_form(%{}))}
  end

  @impl true
  def handle_event("validate", %{"chore" => params}, socket) do
    {:noreply, assign(socket, :form, build_form(FormParams.checkbox(params, "recurring")))}
  end

  @impl true
  def handle_event("save", %{"chore" => params}, socket) do
    params = FormParams.checkbox(params, "recurring")

    case socket.assigns.editing_id do
      id when id in [nil, "new"] ->
        case Chores.create_chore(scope(socket), params) do
          {:ok, chore} ->
            {:noreply, after_save(socket, chore, "Chore created")}

          {:error, changeset} ->
            {:noreply,
             socket
             |> assign(:form, to_form(changeset))
             |> put_flash(:error, "Could not create chore")}
        end

      id ->
        chore = Chores.get_chore!(scope(socket), id)

        case Chores.update_chore(scope(socket), chore, params) do
          {:ok, updated} ->
            {:noreply, after_save(socket, updated, "Chore updated")}

          {:error, changeset} ->
            {:noreply,
             socket
             |> assign(:form, to_form(changeset))
             |> put_flash(:error, "Could not update chore")}
        end
    end
  end

  @impl true
  def handle_event("delete", %{"id" => id}, socket) do
    chore = Chores.get_chore!(scope(socket), id)

    case Chores.delete_chore(scope(socket), chore) do
      {:ok, _} ->
        {:noreply,
         socket |> stream_delete(:chores, chore) |> reload() |> put_flash(:info, "Chore deleted")}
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

  defp build_form(%Chore{} = record) do
    Chores.change_chore(record) |> to_form()
  end

  defp build_form(params) do
    %Chore{} |> Chore.changeset(params) |> to_form()
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_path={@current_path} current_scope={@current_scope}>
      <.header subtitle="Household tasks and their rhythm">Chores</.header>

      <div class="lt-stat-grid">
        <.stat label="Chores" value={@count} variant="accent" />
        <.stat label="Overdue" value={@overdue} variant="warning" />
        <.stat label="Pending time" value={@minutes} detail="min" variant="success" />
      </div>

      <div class="lt-filter-bar" id="chore-filters">
        <.chip label="All areas" active={is_nil(@area)} phx_click="area" value="" />
        <.chip
          :for={area <- @areas}
          label={titleize(area)}
          active={@area == area}
          phx_click="area"
          value={area}
        />
        <.chip label="All statuses" active={is_nil(@status)} phx_click="filter" value="" />
        <.chip
          :for={status <- Chore.statuses()}
          label={titleize(status)}
          active={@status == status}
          phx_click="filter"
          value={status}
        />
      </div>

      <div :if={@editing_id != nil} class="lt-card lt-card--form" id="chore-editor">
        <.form for={@form} id="chore-form" phx-change="validate" phx-submit="save">
          <div class="lt-form-grid">
            <.input field={@form[:title]} type="text" label="Title" />
            <.input field={@form[:area]} type="text" label="Area" />
            <.input
              field={@form[:frequency]}
              type="select"
              label="Frequency"
              options={Enum.map(Chore.frequencies(), &{titleize(&1), &1})}
            />
            <.input field={@form[:duration_min]} type="number" label="Minutes" />
            <.input
              field={@form[:status]}
              type="select"
              label="Status"
              options={Enum.map(Chore.statuses(), &{titleize(&1), &1})}
            />
            <.input field={@form[:recurring]} type="checkbox" label="Recurring" />
            <.input field={@form[:due_at]} type="datetime-local" label="Due" />
          </div>
          <div class="lt-row">
            <.button type="submit" variant="primary">Save chore</.button>
            <.button variant="ghost" phx-click="cancel">Cancel</.button>
          </div>
        </.form>
      </div>

      <div class="lt-list" id="chore-items" phx-update="stream">
        <p id="chore-empty" class="lt-empty-state">No chores match this filter.</p>
        <div :for={{id, chore} <- @streams.chores} id={id} class="lt-item">
          <span class="lt-item__icon">
            <.icon :if={chore.status == "done"} name="check" />
            <.icon :if={chore.status != "done"} name="sparkles" />
          </span>
          <div class="lt-item__main">
            <p class="lt-item__title">{chore.title}</p>
            <p class="lt-item__sub">
              {titleize(chore.area || "general")} · {titleize(chore.frequency)} · {chore.duration_min} min
              <%= if Chore.overdue?(chore) do %>
                <span class="lt-badge lt-badge--warning">Overdue</span>
              <% end %>
            </p>
          </div>
          <div class="lt-item__actions">
            <.button
              :if={chore.status == "pending"}
              variant="primary"
              size="sm"
              phx-click="complete"
              phx-value-id={chore.id}
            >
              Done
            </.button>
            <.button
              :if={chore.status == "done"}
              variant="ghost"
              size="sm"
              phx-click="reopen"
              phx-value-id={chore.id}
            >
              Reopen
            </.button>
            <.button variant="ghost" size="sm" phx-click="edit" phx-value-id={chore.id}>Edit</.button>
            <.button
              variant="danger"
              size="sm"
              data-confirm="Delete this chore?"
              phx-click="delete"
              phx-value-id={chore.id}
            >
              <.icon name="trash" class="lt-btn__icon" />
            </.button>
          </div>
        </div>
      </div>

      <div class="lt-row">
        <.button variant="primary" phx-click="new"><.icon name="plus" class="lt-btn__icon" />
        New chore</.button>
      </div>
    </Layouts.app>
    """
  end

  defp titleize(value) when is_binary(value),
    do: value |> String.replace("_", " ") |> String.capitalize()

  defp titleize(_value), do: ""
end
