defmodule LifeTrackerWeb.GamingLive do
  use LifeTrackerWeb, :live_view

  alias LifeTracker.Gaming
  alias LifeTracker.Events
  alias LifeTracker.Gaming.Session

  @impl true
  def mount(_params, _session, socket) do
    socket =
      socket
      |> assign(:current_path, "/gaming")
      |> assign(:game, nil)
      |> assign(:platform, nil)
      |> assign(:editing_id, nil)
      |> assign(:form, build_form(%{}))
      |> reload()

    if connected?(socket), do: Events.subscribe("game_sessions", scope(socket).user.id)

    {:ok, socket}
  end

  defp scope(socket), do: socket.assigns.current_scope

  defp reload(socket) do
    sessions =
      Gaming.list_sessions(scope(socket),
        game: socket.assigns.game,
        platform: socket.assigns.platform
      )

    socket
    |> assign(:count, length(sessions))
    |> assign(:minutes, Gaming.total_minutes(sessions))
    |> assign(:wins, Gaming.wins(sessions))
    |> assign(:games, Gaming.games(scope(socket)))
    |> stream(:sessions, sessions, reset: true)
  end

  @impl true
  def handle_event("game", %{"value" => value}, socket) do
    game = if value == "", do: nil, else: value

    {:noreply, socket |> assign(:game, game) |> reload()}
  end

  @impl true
  def handle_event("platform", %{"value" => value}, socket) do
    platform = if value == "", do: nil, else: value

    {:noreply, socket |> assign(:platform, platform) |> reload()}
  end

  @impl true
  def handle_event("new", _params, socket) do
    {:noreply, socket |> assign(:editing_id, "new") |> assign(:form, build_form(%{}))}
  end

  @impl true
  def handle_event("edit", %{"id" => id}, socket) do
    session = Gaming.get_session!(scope(socket), id)

    {:noreply,
     socket
     |> assign(:editing_id, id)
     |> assign(:form, build_form(session))
     |> stream_insert(:sessions, session)}
  end

  @impl true
  def handle_event("cancel", _params, socket) do
    {:noreply, socket |> assign(:editing_id, nil) |> assign(:form, build_form(%{}))}
  end

  @impl true
  def handle_event("validate", %{"session" => params}, socket) do
    {:noreply, assign(socket, :form, validate_form(params))}
  end

  @impl true
  def handle_event("save", %{"session" => params}, socket) do
    case socket.assigns.editing_id do
      id when id in [nil, "new"] ->
        case Gaming.create_session(scope(socket), params) do
          {:ok, session} ->
            {:noreply, after_save(socket, session, "Session logged")}

          {:error, changeset} ->
            {:noreply,
             socket
             |> assign(:form, to_form(changeset))
             |> put_flash(:error, "Could not log session")}
        end

      id ->
        session = Gaming.get_session!(scope(socket), id)

        case Gaming.update_session(scope(socket), session, params) do
          {:ok, updated} ->
            {:noreply, after_save(socket, updated, "Session updated")}

          {:error, changeset} ->
            {:noreply,
             socket
             |> assign(:form, to_form(changeset))
             |> put_flash(:error, "Could not update session")}
        end
    end
  end

  @impl true
  def handle_event("delete", %{"id" => id}, socket) do
    session = Gaming.get_session!(scope(socket), id)

    case Gaming.delete_session(scope(socket), session) do
      {:ok, _} ->
        {:noreply,
         socket
         |> stream_delete(:sessions, session)
         |> reload()
         |> put_flash(:info, "Session deleted")}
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

  defp build_form(%Session{} = record) do
    Gaming.change_session(record) |> to_form()
  end

  defp build_form(params) do
    %Session{} |> Session.changeset(params) |> to_form()
  end

  # Errors only surface once the user has interacted with the form.
  defp validate_form(params) do
    %Session{}
    |> Session.changeset(params)
    |> Map.put(:action, :validate)
    |> to_form()
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_path={@current_path} current_scope={@current_scope}>
      <.header subtitle="Play time, platforms, and results">Gaming</.header>

      <div class="lt-stat-grid">
        <.stat label="Sessions" value={@count} variant="accent" />
        <.stat label="Minutes" value={@minutes} detail="in view" />
        <.stat label="Wins" value={@wins} variant="success" />
      </div>

      <div class="lt-filter-bar" id="gaming-filters">
        <.chip label="All games" active={is_nil(@game)} phx_click="game" value="" />
        <.chip
          :for={game <- @games}
          label={game}
          active={@game == game}
          phx_click="game"
          value={game}
        />
        <.chip label="All platforms" active={is_nil(@platform)} phx_click="platform" value="" />
        <.chip
          :for={platform <- Session.platforms()}
          label={titleize(platform)}
          active={@platform == platform}
          phx_click="platform"
          value={platform}
        />
      </div>

      <div :if={@editing_id != nil} class="lt-card lt-card--form" id="session-editor">
        <.form for={@form} id="session-form" phx-change="validate" phx-submit="save">
          <div class="lt-form-grid">
            <.input field={@form[:game]} type="text" label="Game" />
            <.input
              field={@form[:platform]}
              type="select"
              label="Platform"
              options={Enum.map(Session.platforms(), &{titleize(&1), &1})}
            />
            <.input
              field={@form[:outcome]}
              type="select"
              label="Outcome"
              options={Enum.map(Session.outcomes(), &{titleize(&1), &1})}
            />
            <.input field={@form[:duration_min]} type="number" label="Minutes" />
            <.input field={@form[:score]} type="number" label="Score" />
            <.input field={@form[:session_at]} type="datetime-local" label="When" />
            <.input field={@form[:notes]} type="textarea" label="Notes" />
          </div>
          <div class="lt-row">
            <.button type="submit" variant="primary">Save session</.button>
            <.button variant="ghost" phx-click="cancel">Cancel</.button>
          </div>
        </.form>
      </div>

      <p :if={@count == 0} id="session-empty" class="lt-empty-state">
        No sessions match this filter.
      </p>

      <div class="lt-list" id="session-items" phx-update="stream">
        <div :for={{id, session} <- @streams.sessions} id={id} class="lt-item">
          <span class="lt-item__icon"><.icon name="gamepad" /></span>
          <div class="lt-item__main">
            <p class="lt-item__title">{session.game}</p>
            <p class="lt-item__sub">
              {titleize(session.platform)} · {session.duration_min} min · {titleize(session.outcome)}
              <%= if session.score do %>
                · score {session.score}
              <% end %>
            </p>
          </div>
          <div class="lt-item__actions">
            <.button variant="ghost" size="sm" phx-click="edit" phx-value-id={session.id}>Edit</.button>
            <.button
              variant="danger"
              size="sm"
              data-confirm="Delete this session?"
              phx-click="delete"
              phx-value-id={session.id}
            >
              <.icon name="trash" class="lt-btn__icon" />
            </.button>
          </div>
        </div>
      </div>

      <div class="lt-row">
        <.button variant="primary" phx-click="new"><.icon name="plus" class="lt-btn__icon" />
        Log session</.button>
      </div>
    </Layouts.app>
    """
  end

  defp titleize(value) when is_binary(value),
    do: value |> String.replace("_", " ") |> String.capitalize()

  defp titleize(_value), do: ""
end
