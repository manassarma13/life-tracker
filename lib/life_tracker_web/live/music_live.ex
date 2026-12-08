defmodule LifeTrackerWeb.MusicLive do
  use LifeTrackerWeb, :live_view

  alias LifeTracker.Music
  alias LifeTracker.Events
  alias LifeTracker.Music.Track
  alias LifeTrackerWeb.FormParams

  @impl true
  def mount(_params, _session, socket) do
    socket =
      socket
      |> assign(:current_path, "/music")
      |> assign(:genre, nil)
      |> assign(:favorites, nil)
      |> assign(:editing_id, nil)
      |> assign(:form, build_form(%{}))
      |> reload()

    if connected?(socket), do: Events.subscribe("tracks", scope(socket).user.id)

    {:ok, socket}
  end

  defp scope(socket), do: socket.assigns.current_scope

  defp reload(socket) do
    tracks =
      Music.list_tracks(scope(socket),
        genre: socket.assigns.genre,
        favorites: socket.assigns.favorites
      )

    seconds = tracks |> Enum.map(& &1.duration_sec) |> Enum.sum()

    socket
    |> assign(:count, length(tracks))
    |> assign(:minutes, div(seconds, 60))
    |> assign(:weekly_minutes, Music.weekly_minutes(scope(socket)))
    |> assign(:favorites_count, tracks |> Enum.filter(& &1.favorite) |> length())
    |> assign(:genres, Music.genres(scope(socket)))
    |> stream(:tracks, tracks, reset: true)
  end

  @impl true
  def handle_event("genre", %{"value" => value}, socket) do
    genre = if value == "", do: nil, else: value

    {:noreply, socket |> assign(:genre, genre) |> reload()}
  end

  @impl true
  def handle_event("favorites", %{"value" => value}, socket) do
    favorites = if value == "all", do: nil, else: true

    {:noreply, socket |> assign(:favorites, favorites) |> reload()}
  end

  @impl true
  def handle_event("rate", %{"id" => id, "value" => value}, socket) do
    track = Music.get_track!(scope(socket), id)

    case Music.rate_track(scope(socket), track, parse_int(value)) do
      {:ok, updated} ->
        {:noreply,
         socket
         |> stream_insert(:tracks, updated)
         |> reload()
         |> put_flash(:info, "Rated #{updated.rating}/5")}
    end
  end

  @impl true
  def handle_event("new", _params, socket) do
    {:noreply, socket |> assign(:editing_id, "new") |> assign(:form, build_form(%{}))}
  end

  @impl true
  def handle_event("edit", %{"id" => id}, socket) do
    track = Music.get_track!(scope(socket), id)

    {:noreply,
     socket
     |> assign(:editing_id, id)
     |> assign(:form, build_form(track))
     |> stream_insert(:tracks, track)}
  end

  @impl true
  def handle_event("cancel", _params, socket) do
    {:noreply, socket |> assign(:editing_id, nil) |> assign(:form, build_form(%{}))}
  end

  @impl true
  def handle_event("validate", %{"track" => params}, socket) do
    changeset = %Track{} |> Track.changeset(FormParams.checkbox(params, "favorite"))
    {:noreply, assign(socket, :form, to_form(changeset, action: :validate))}
  end

  @impl true
  def handle_event("save", %{"track" => params}, socket) do
    params = FormParams.checkbox(params, "favorite")

    case socket.assigns.editing_id do
      id when id in [nil, "new"] ->
        case Music.create_track(scope(socket), params) do
          {:ok, track} ->
            {:noreply, after_save(socket, track, "Track added")}

          {:error, changeset} ->
            {:noreply,
             socket
             |> assign(:form, to_form(changeset))
             |> put_flash(:error, "Could not add track")}
        end

      id ->
        track = Music.get_track!(scope(socket), id)

        case Music.update_track(scope(socket), track, params) do
          {:ok, updated} ->
            {:noreply, after_save(socket, updated, "Track updated")}

          {:error, changeset} ->
            {:noreply,
             socket
             |> assign(:form, to_form(changeset))
             |> put_flash(:error, "Could not update track")}
        end
    end
  end

  @impl true
  def handle_event("delete", %{"id" => id}, socket) do
    track = Music.get_track!(scope(socket), id)

    case Music.delete_track(scope(socket), track) do
      {:ok, _} ->
        {:noreply,
         socket |> stream_delete(:tracks, track) |> reload() |> put_flash(:info, "Track deleted")}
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

  defp build_form(%Track{} = record) do
    Music.change_track(record) |> to_form()
  end

  defp build_form(params) do
    %Track{} |> Track.changeset(params) |> to_form()
  end

  defp parse_int(value) do
    case Integer.parse(to_string(value)) do
      {int, _} -> int
      :error -> 0
    end
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_path={@current_path} current_scope={@current_scope}>
      <.header subtitle="Rotation, ratings, and favorites">Music</.header>

      <div class="lt-stat-grid">
        <.stat label="Tracks" value={@count} variant="accent" />
        <.stat label="Minutes" value={@minutes} detail="in view" />
        <.stat label="This week" value={@weekly_minutes} detail="min" variant="success" />
        <.stat label="Favorites" value={@favorites_count} variant="warning" />
      </div>

      <div class="lt-filter-bar" id="music-filters">
        <.chip label="All genres" active={is_nil(@genre)} phx_click="genre" value="" />
        <.chip
          :for={genre <- @genres}
          label={titleize(genre)}
          active={@genre == genre}
          phx_click="genre"
          value={genre}
        />
        <.chip label="Favorites" active={!is_nil(@favorites)} phx_click="favorites" value="favorites" />
        <.chip label="All tracks" active={is_nil(@favorites)} phx_click="favorites" value="all" />
      </div>

      <div :if={@editing_id != nil} class="lt-card lt-card--form" id="music-editor">
        <.form for={@form} id="music-form" phx-change="validate" phx-submit="save">
          <div class="lt-form-grid">
            <.input field={@form[:title]} type="text" label="Title" />
            <.input field={@form[:artist]} type="text" label="Artist" />
            <.input field={@form[:album]} type="text" label="Album" />
            <.input field={@form[:genre]} type="text" label="Genre" />
            <.input field={@form[:duration_sec]} type="number" label="Duration (seconds)" />
            <.input field={@form[:rating]} type="number" label="Rating (0-5)" />
            <.input field={@form[:play_count]} type="number" label="Play count" />
            <.input field={@form[:favorite]} type="checkbox" label="Favorite" />
            <.input field={@form[:listened_at]} type="datetime-local" label="Last listened" />
          </div>
          <div class="lt-row">
            <.button type="submit" variant="primary">Save track</.button>
            <.button variant="ghost" phx-click="cancel">Cancel</.button>
          </div>
        </.form>
      </div>

      <p :if={@count == 0} id="track-empty" class="lt-empty-state">
        No tracks match this filter.
      </p>

      <div class="lt-list" id="music-items" phx-update="stream">
        <div :for={{id, track} <- @streams.tracks} id={id} class="lt-item">
          <span class="lt-item__icon"><.icon name="music" /></span>
          <div class="lt-item__main">
            <p class="lt-item__title">{track.title}</p>
            <p class="lt-item__sub">
              {track.artist} · {titleize(track.genre || "other")} · {div(track.duration_sec, 60)} min · {track.play_count} plays ·
              <span class="lt-badge lt-badge--info">{Track.activity(track)}</span>
            </p>
            <div class="lt-stars">
              <.icon :for={star <- 1..5} name="star" class={track.rating >= star && "is-filled"} />
            </div>
          </div>
          <div class="lt-item__actions">
            <.button
              :for={star <- 1..5}
              variant="ghost"
              size="sm"
              phx-click="rate"
              phx-value-id={track.id}
              phx-value-value={star}
            >
              {star}
            </.button>
            <.button variant="ghost" size="sm" phx-click="edit" phx-value-id={track.id}>Edit</.button>
            <.button
              variant="danger"
              size="sm"
              data-confirm="Delete this track?"
              phx-click="delete"
              phx-value-id={track.id}
            >
              <.icon name="trash" class="lt-btn__icon" />
            </.button>
          </div>
        </div>
      </div>

      <div class="lt-row">
        <.button variant="primary" phx-click="new"><.icon name="plus" class="lt-btn__icon" />
        Add track</.button>
      </div>
    </Layouts.app>
    """
  end

  defp titleize(value) when is_binary(value),
    do: value |> String.replace("_", " ") |> String.capitalize()

  defp titleize(_value), do: ""
end
