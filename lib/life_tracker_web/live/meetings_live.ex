defmodule LifeTrackerWeb.MeetingsLive do
  use LifeTrackerWeb, :live_view

  alias LifeTracker.Meetings
  alias LifeTracker.Events
  alias LifeTracker.Meetings.Meeting

  @impl true
  def mount(_params, _session, socket) do
    socket =
      socket
      |> assign(:current_path, "/meetings")
      |> assign(:date, nil)
      |> assign(:status, nil)
      |> assign(:editing_id, nil)
      |> assign(:attendees_text, "")
      |> assign(:form, build_form(%{}))
      |> reload()

    if connected?(socket), do: Events.subscribe("meetings", scope(socket).user.id)

    {:ok, socket}
  end

  defp scope(socket), do: socket.assigns.current_scope

  defp reload(socket) do
    meetings =
      Meetings.list_meetings(scope(socket),
        date: socket.assigns.date,
        status: socket.assigns.status
      )

    socket
    |> assign(:count, length(meetings))
    |> assign(:minutes, Meetings.total_minutes(meetings))
    |> stream(:meetings, meetings, reset: true)
  end

  @impl true
  def handle_event("filter", %{"value" => value}, socket) do
    status = if value == "", do: nil, else: value

    {:noreply, socket |> assign(:status, status) |> reload()}
  end

  @impl true
  def handle_event("range", %{"value" => value}, socket) do
    date = if value == "today", do: Date.utc_today(), else: nil

    {:noreply, socket |> assign(:date, date) |> reload()}
  end

  @impl true
  def handle_event("mark", %{"id" => id, "value" => value}, socket) do
    meeting = Meetings.get_meeting!(scope(socket), id)

    case Meetings.mark_meeting(scope(socket), meeting, value) do
      {:ok, updated} ->
        {:noreply,
         socket
         |> stream_insert(:meetings, updated)
         |> reload()
         |> put_flash(:info, "Meeting #{value}")}
    end
  end

  @impl true
  def handle_event("new", _params, socket) do
    {:noreply,
     socket
     |> assign(:editing_id, "new")
     |> assign(:attendees_text, "")
     |> assign(:form, build_form(%{}))}
  end

  @impl true
  def handle_event("edit", %{"id" => id}, socket) do
    meeting = Meetings.get_meeting!(scope(socket), id)

    {:noreply,
     socket
     |> assign(:editing_id, id)
     |> assign(:attendees_text, Enum.join(meeting.attendees, ", "))
     |> assign(:form, build_form(meeting))
     |> stream_insert(:meetings, meeting)}
  end

  @impl true
  def handle_event("cancel", _params, socket) do
    {:noreply,
     socket
     |> assign(:editing_id, nil)
     |> assign(:attendees_text, "")
     |> assign(:form, build_form(%{}))}
  end

  @impl true
  def handle_event("validate", %{"meeting" => params}, socket) do
    {:noreply,
     socket
     |> assign(:attendees_text, Map.get(params, "attendees", ""))
     |> assign(:form, build_form(normalize(params)))}
  end

  @impl true
  def handle_event("save", %{"meeting" => params}, socket) do
    attrs = normalize(params)

    case socket.assigns.editing_id do
      id when id in [nil, "new"] ->
        case Meetings.create_meeting(scope(socket), attrs) do
          {:ok, meeting} ->
            {:noreply, after_save(socket, meeting, "Meeting created")}

          {:error, changeset} ->
            {:noreply,
             socket
             |> assign(:form, to_form(changeset))
             |> put_flash(:error, "Could not create meeting")}
        end

      id ->
        meeting = Meetings.get_meeting!(scope(socket), id)

        case Meetings.update_meeting(scope(socket), meeting, attrs) do
          {:ok, updated} ->
            {:noreply, after_save(socket, updated, "Meeting updated")}

          {:error, changeset} ->
            {:noreply,
             socket
             |> assign(:form, to_form(changeset))
             |> put_flash(:error, "Could not update meeting")}
        end
    end
  end

  @impl true
  def handle_event("delete", %{"id" => id}, socket) do
    meeting = Meetings.get_meeting!(scope(socket), id)

    case Meetings.delete_meeting(scope(socket), meeting) do
      {:ok, _} ->
        {:noreply,
         socket
         |> stream_delete(:meetings, meeting)
         |> reload()
         |> put_flash(:info, "Meeting deleted")}
    end
  end

  defp after_save(socket, _item, message) do
    socket
    |> assign(:editing_id, nil)
    |> assign(:attendees_text, "")
    |> assign(:form, build_form(%{}))
    |> reload()
    |> put_flash(:info, message)
  end

  defp normalize(params) do
    case Map.get(params, "attendees") do
      nil -> params
      value when is_list(value) -> params
      value -> Map.put(params, "attendees", split_attendees(value))
    end
  end

  defp split_attendees(value) do
    value
    |> String.split(",", trim: true)
    |> Enum.map(&String.trim/1)
    |> Enum.reject(&(&1 == ""))
  end

  @impl true
  def handle_info({:changed, _topic, _action, _item}, socket) do
    {:noreply, reload(socket)}
  end

  defp build_form(%Meeting{} = record) do
    Meetings.change_meeting(record) |> to_form()
  end

  defp build_form(params) do
    %Meeting{} |> Meeting.changeset(params) |> to_form()
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_path={@current_path} current_scope={@current_scope}>
      <.header subtitle="Agendas, outcomes, and attendees">Meetings</.header>

      <div class="lt-stat-grid">
        <.stat label="Meetings" value={@count} variant="accent" />
        <.stat label="Minutes" value={@minutes} detail="in view" variant="success" />
      </div>

      <div class="lt-filter-bar" id="meeting-filters">
        <.chip label="All days" active={is_nil(@date)} phx_click="range" value="all" />
        <.chip label="Today" active={!is_nil(@date)} phx_click="range" value="today" />
        <.chip label="All statuses" active={is_nil(@status)} phx_click="filter" value="" />
        <.chip
          :for={status <- Meeting.statuses()}
          label={titleize(status)}
          active={@status == status}
          phx_click="filter"
          value={status}
        />
      </div>

      <div :if={@editing_id != nil} class="lt-card lt-card--form" id="meeting-editor">
        <.form for={@form} id="meeting-form" phx-change="validate" phx-submit="save">
          <div class="lt-form-grid">
            <.input field={@form[:title]} type="text" label="Title" />
            <.input
              field={@form[:status]}
              type="select"
              label="Status"
              options={Enum.map(Meeting.statuses(), &{titleize(&1), &1})}
            />
            <.input field={@form[:meeting_at]} type="datetime-local" label="When" />
            <.input field={@form[:duration_min]} type="number" label="Minutes" />
            <.input field={@form[:location]} type="text" label="Location" />
            <.input
              field={@form[:attendees]}
              type="text"
              label="Attendees (comma separated)"
              value={@attendees_text}
            />
            <.input field={@form[:agenda]} type="textarea" label="Agenda" />
            <.input field={@form[:outcome]} type="textarea" label="Outcome" />
          </div>
          <div class="lt-row">
            <.button type="submit" variant="primary">Save meeting</.button>
            <.button variant="ghost" phx-click="cancel">Cancel</.button>
          </div>
        </.form>
      </div>

      <div class="lt-list" id="meeting-items" phx-update="stream">
        <p id="meeting-empty" class="lt-empty-state">No meetings match this filter.</p>
        <div :for={{id, meeting} <- @streams.meetings} id={id} class="lt-card">
          <div class="lt-card__head">
            <h2 class="lt-card__title">{meeting.title}</h2>
            <p class="lt-card__meta">
              {Calendar.strftime(meeting.meeting_at, "%b %d, %H:%M")} · {meeting.duration_min} min
              <span class={["lt-badge", badge_class(meeting.status)]}>{titleize(meeting.status)}</span>
            </p>
          </div>
          <div class="lt-card__body">
            <p :if={meeting.agenda} class="lt-item__sub">{meeting.agenda}</p>
            <p :if={meeting.outcome} class="lt-item__sub">{meeting.outcome}</p>
            <p :if={meeting.attendees != []} class="lt-item__sub">
              {Enum.join(meeting.attendees, ", ")}
            </p>
            <p :if={meeting.location} class="lt-item__sub">{meeting.location}</p>

            <div class="lt-row">
              <.button
                variant="ghost"
                size="sm"
                phx-click="mark"
                phx-value-id={meeting.id}
                phx-value-value="completed"
              >
                Complete
              </.button>
              <.button
                variant="ghost"
                size="sm"
                phx-click="mark"
                phx-value-id={meeting.id}
                phx-value-value="cancelled"
              >
                Cancel
              </.button>
              <.button variant="ghost" size="sm" phx-click="edit" phx-value-id={meeting.id}>Edit</.button>
              <.button
                variant="danger"
                size="sm"
                data-confirm="Delete this meeting?"
                phx-click="delete"
                phx-value-id={meeting.id}
              >
                <.icon name="trash" class="lt-btn__icon" />
              </.button>
            </div>
          </div>
        </div>
      </div>

      <div class="lt-row">
        <.button variant="primary" phx-click="new"><.icon name="plus" class="lt-btn__icon" />
        New meeting</.button>
      </div>
    </Layouts.app>
    """
  end

  defp badge_class("completed"), do: "lt-badge--success"
  defp badge_class("cancelled"), do: "lt-badge--danger"
  defp badge_class(_), do: "lt-badge--info"

  defp titleize(value) when is_binary(value),
    do: value |> String.replace("_", " ") |> String.capitalize()

  defp titleize(_value), do: ""
end
