defmodule LifeTrackerWeb.Layouts do
  @moduledoc """
  Application layout: grouped sidebar on desktop, sticky top bar plus fixed
  bottom navigation (with a slide-up "More" sheet) on mobile.
  """
  use LifeTrackerWeb, :html

  embed_templates "layouts/*"

  @nav_groups [
    {"Life",
     [
       {"/", "Dashboard", "dashboard"},
       {"/meals", "Meals", "utensils"},
       {"/diet/goals", "Diet Goals", "target"},
       {"/workouts", "Workouts", "dumbbell"},
       {"/vitals", "Vitals", "heart"}
     ]},
    {"Work",
     [
       {"/office", "Office", "briefcase"},
       {"/meetings", "Meetings", "calendar"}
     ]},
    {"Home",
     [
       {"/chores", "Chores", "sparkles"}
     ]},
    {"Play",
     [
       {"/music", "Music", "music"},
       {"/gaming", "Gaming", "gamepad"}
     ]},
    {"Account",
     [
       {"/settings", "Settings", "settings"}
     ]}
  ]

  @doc "Navigation groups rendered by the sidebar and the mobile sheet."
  def nav_groups, do: @nav_groups

  @doc "Primary bottom nav destinations; everything else lives in the sheet."
  def bottom_nav do
    [
      {"/", "Dashboard", "dashboard"},
      {"/meals", "Meals", "utensils"},
      {"/chores", "Chores", "sparkles"},
      {"/office", "Office", "briefcase"}
    ]
  end

  @doc """
  Renders your app layout.

      <Layouts.app flash={@flash} current_path={@current_path}>
        <h1>Content</h1>
      </Layouts.app>
  """
  attr :flash, :map, required: true, doc: "the map of flash messages"
  attr :current_path, :string, default: nil, doc: "the path of the current page"
  attr :current_scope, :map, default: nil, doc: "the current scope"

  slot :inner_block, required: true

  def app(assigns) do
    ~H"""
    <div class="lt-shell">
      <aside class="lt-sidebar">
        <div class="lt-brand">
          <span class="lt-brand__mark">
            <.icon name="pulse" class="lt-brand__icon" />
          </span>
          <span class="lt-brand__name">LifeTracker</span>
        </div>

        <nav class="lt-nav" aria-label="Sections">
          <%= for {group, items} <- nav_groups() do %>
            <div class="lt-nav__group">
              <p class="lt-nav__group-title">{group}</p>
              <%= for {dest, label, icon} <- items do %>
                <.link
                  navigate={dest}
                  class={[
                    "lt-nav-link",
                    @current_path == dest && "is-active"
                  ]}
                  aria-current={@current_path == dest && "page"}
                >
                  <.icon name={icon} class="lt-nav-link__icon" />
                  <span>{label}</span>
                </.link>
              <% end %>
            </div>
          <% end %>
        </nav>

        <div class="lt-sidebar__foot">
          <.theme_toggle />
        </div>
      </aside>

      <div class="lt-main-col">
        <header class="lt-topbar">
          <.link navigate={~p"/"} class="lt-brand lt-brand--compact">
            <span class="lt-brand__mark">
              <.icon name="pulse" class="lt-brand__icon" />
            </span>
            <span class="lt-brand__name">LifeTracker</span>
          </.link>
          <.theme_toggle id="theme-toggle-topbar" />
        </header>

        <main class="lt-main">
          {render_slot(@inner_block)}
        </main>
      </div>

      <nav class="lt-bottom-nav" aria-label="Primary">
        <%= for {dest, label, icon} <- bottom_nav() do %>
          <.link
            navigate={dest}
            class={[
              "lt-bottom-nav__item",
              @current_path == dest && "is-active"
            ]}
            aria-current={@current_path == dest && "page"}
          >
            <.icon name={icon} class="lt-bottom-nav__icon" />
            <span class="lt-bottom-nav__label">{label}</span>
          </.link>
        <% end %>
        <button
          type="button"
          id="nav-more"
          class="lt-bottom-nav__item"
          data-open-more
          aria-controls="more-sheet"
        >
          <.icon name="chevron-down" class="lt-bottom-nav__icon" />
          <span class="lt-bottom-nav__label">More</span>
        </button>
      </nav>

      <div id="more-scrim" class="lt-scrim" data-close-more></div>
      <div id="more-sheet" class="lt-sheet" role="dialog" aria-label="More pages">
        <div class="lt-sheet__head">
          <p class="lt-sheet__title">All pages</p>
          <button
            type="button"
            class="lt-btn lt-btn--ghost lt-btn--icon"
            data-close-more
            aria-label="Close"
          >
            <.icon name="x-mark" class="lt-btn__icon" />
          </button>
        </div>
        <%= for {group, items} <- nav_groups() do %>
          <div class="lt-sheet__group">
            <p class="lt-nav__group-title">{group}</p>
            <%= for {dest, label, icon} <- items do %>
              <.link
                navigate={dest}
                class={[
                  "lt-nav-link",
                  @current_path == dest && "is-active"
                ]}
                data-close-more
              >
                <.icon name={icon} class="lt-nav-link__icon" />
                <span>{label}</span>
              </.link>
            <% end %>
          </div>
        <% end %>
      </div>

      <.flash_group flash={@flash} />
    </div>
    """
  end

  @doc "Shows the flash group with standard titles and content."
  attr :flash, :map, required: true, doc: "the map of flash messages"
  attr :id, :string, default: "flash-group", doc: "the optional id of flash container"

  def flash_group(assigns) do
    ~H"""
    <div id={@id} aria-live="polite">
      <.flash kind={:info} title={gettext("Success!")} flash={@flash} />
      <.flash kind={:error} title={gettext("Error!")} flash={@flash} />

      <.flash
        id="client-error"
        kind={:error}
        title={gettext("We can't find the internet")}
        phx-disconnected={show(".lt-flash--error #client-error")}
        phx-connected={hide("#client-error")}
        hidden
      >
        {gettext("Attempting to reconnect")}
        <.icon name="arrow-right" class="lt-flash__icon" />
      </.flash>

      <.flash
        id="server-error"
        kind={:error}
        title={gettext("Something went wrong!")}
        phx-disconnected={show(".lt-flash--error #server-error")}
        phx-connected={hide("#server-error")}
        hidden
      >
        {gettext("Attempting to reconnect")}
        <.icon name="arrow-right" class="lt-flash__icon" />
      </.flash>
    </div>
    """
  end

  @doc "Light/dark theme toggle, handled by assets/js/app.js."
  attr :id, :string, default: "theme-toggle", doc: "the id of the toggle button"

  def theme_toggle(assigns) do
    ~H"""
    <button
      type="button"
      id={@id}
      class="lt-theme-toggle"
      data-theme-toggle
      aria-pressed="false"
      aria-label={gettext("Toggle dark theme")}
    >
      <.icon name="sun" class="lt-theme-toggle__icon lt-theme-toggle__icon--sun" />
      <.icon name="moon" class="lt-theme-toggle__icon lt-theme-toggle__icon--moon" />
    </button>
    """
  end
end
