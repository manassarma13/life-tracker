defmodule LifeTrackerWeb.CoreComponents do
  @moduledoc """
  Provides core UI components, styled with the plain CSS design system in
  `assets/css/` (tokens, layout, components). No CSS framework is used - every
  component maps onto an `lt-*` class defined in those stylesheets.
  """
  use Phoenix.Component
  use Gettext, backend: LifeTrackerWeb.Gettext

  alias Phoenix.LiveView.JS

  @icons %{
    "dashboard" => ["M4 4h7v7H4z", "M13 4h7v5h-7z", "M4 13h7v7H4z", "M13 12h7v8h-7z"],
    "utensils" => [
      "M8 3v6",
      "M6 3v4a2 2 0 0 0 2 2",
      "M10 3v4a2 2 0 0 1-2 2",
      "M8 9v12",
      "M17 3l3 4-3 3v9"
    ],
    "target" => ["M12 4a8 8 0 1 0 0 16 8 8 0 1 0 0-16", "M12 8a4 4 0 1 0 0 8 4 4 0 1 0 0-8"],
    "dumbbell" => ["M4 8v8", "M6 6v10", "M18 6v10", "M20 8v8", "M6 12h12"],
    "heart" => ["M12 20c-5-4-8-7-8-10a4 4 0 0 1 8-2 4 4 0 0 1 8 2c0 3-3 6-8 10z"],
    "pulse" => ["M3 12h4l2-4 3 8 2-4h6"],
    "briefcase" => [
      "M4 8h16v10a2 2 0 0 1-2 2H6a2 2 0 0 1-2-2z",
      "M9 8V6a2 2 0 0 1 2-2h2a2 2 0 0 1 2 2v2",
      "M4 12h16"
    ],
    "calendar" => ["M5 5h14v14a2 2 0 0 1-2 2H7a2 2 0 0 1-2-2z", "M5 10h14", "M8 3v4", "M16 3v4"],
    "sparkles" => [
      "M12 4l1.5 3.5L17 9l-3.5 1.5L12 13l-1.5-3.5L7 9l3.5-1.5z",
      "M18 15l.8 1.8 1.8.8-1.8.8-.8 1.8-.8-1.8-1.8-.8 1.8-.8z"
    ],
    "music" => [
      "M9 18V6l10-2v12",
      "M9 18a3 3 0 1 1-3-3 3 3 0 0 1 3 3z",
      "M19 18a3 3 0 1 1-3-3 3 3 0 0 1 3 3z"
    ],
    "gamepad" => [
      "M7 10h10a4 4 0 0 1 4 4v1a3 3 0 0 1-3 3h-1l-1-2H8l-1 2H6a3 3 0 0 1-3-3v-1a4 4 0 0 1 4-4z",
      "M9 13h2",
      "M10 12v2",
      "M16 13h1"
    ],
    "sun" => [
      "M12 8a4 4 0 1 0 0 8 4 4 0 1 0 0-8",
      "M12 2v2",
      "M12 20v2",
      "M2 12h2",
      "M20 12h2",
      "M4.9 4.9l1.4 1.4",
      "M17.7 17.7l1.4 1.4",
      "M19.1 4.9l-1.4 1.4",
      "M6.3 17.7l-1.4 1.4"
    ],
    "moon" => ["M20 14a8 8 0 1 1-8-8 6 6 0 0 0 8 8z"],
    "pencil" => ["M4 17l3 1 11-11-4-4L4 13z", "M14 5l4 4"],
    "trash" => [
      "M4 7h16",
      "M9 7V5a1 1 0 0 1 1-1h4a1 1 0 0 1 1 1v2",
      "M6 7l1 12a2 2 0 0 0 2 2h6a2 2 0 0 0 2-2l1-12",
      "M10 11v6",
      "M14 11v6"
    ],
    "plus" => ["M12 5v14", "M5 12h14"],
    "check" => ["M5 13l4 4L19 7"],
    "x-mark" => ["M6 6l12 12", "M18 6L6 18"],
    "chevron-down" => ["M6 9l6 6 6-6"],
    "arrow-right" => ["M5 12h14", "M13 6l6 6-6 6"],
    "star" => ["M12 4l2.6 5.6 6 .8-4.4 4.2 1.1 6-5.3-2.9-5.3 2.9 1.1-6L3.4 10.4l6-.8z"],
    "clock" => ["M12 4a8 8 0 1 0 0 16 8 8 0 1 0 0-16", "M12 8v4l3 2"],
    "repeat" => ["M4 10a3 3 0 0 1 3-3h9l2 2", "M20 14a3 3 0 0 1-3 3h-9l-2-2"],
    "info" => ["M12 4a8 8 0 1 0 0 16 8 8 0 1 0 0-16", "M12 11v5", "M12 8h.01"],
    "exclamation" => ["M12 4a8 8 0 1 0 0 16 8 8 0 1 0 0-16", "M12 8v5", "M12 16h.01"],
    "flag" => ["M6 4v16", "M6 5h10l-2 4 2 4H6"],
    "bolt" => ["M13 3L6 13h5l-2 8 9-11h-5z"],
    "search" => ["M11 4a7 7 0 1 0 0 14 7 7 0 1 0 0-14", "M16 16l4 4"],
    "settings" => [
      "M4 7h16",
      "M4 12h16",
      "M4 17h16",
      "M9 7a2 2 0 1 0 4 0 2 2 0 1 0-4 0",
      "M14 12a2 2 0 1 0 4 0 2 2 0 1 0-4 0",
      "M7 17a2 2 0 1 0 4 0 2 2 0 1 0-4 0"
    ]
  }

  @doc """
  Renders an inline SVG icon.

      <.icon name="heart" class="lt-item__icon-svg" />
  """
  attr :name, :string, required: true
  attr :class, :any, default: nil

  def icon(assigns) do
    paths = Map.get(@icons, assigns.name, ["M12 12h.01"])

    assigns = assign(assigns, :paths, paths)

    ~H"""
    <svg viewBox="0 0 24 24" class={@class} aria-hidden="true">
      <path :for={path <- @paths} d={path} />
    </svg>
    """
  end

  @doc """
  Renders flash notices.
  """
  attr :id, :string, doc: "the optional id of flash container"
  attr :flash, :map, default: %{}, doc: "the map of flash messages to display"
  attr :title, :string, default: nil
  attr :kind, :atom, values: [:info, :error], doc: "used for styling and flash lookup"
  attr :rest, :global, doc: "the arbitrary HTML attributes to add to the flash container"

  slot :inner_block, doc: "the optional inner block that renders the flash message"

  def flash(assigns) do
    assigns = assign_new(assigns, :id, fn -> "flash-#{assigns.kind}" end)

    ~H"""
    <div
      :if={msg = render_slot(@inner_block) || Phoenix.Flash.get(@flash, @kind)}
      id={@id}
      phx-click={JS.push("lv:clear-flash", value: %{key: @kind}) |> hide("##{@id}")}
      role="alert"
      class={["lt-flash", @kind == :info && "lt-flash--info", @kind == :error && "lt-flash--error"]}
      {@rest}
    >
      <.icon :if={@kind == :info} name="info" class="lt-flash__icon" />
      <.icon :if={@kind == :error} name="exclamation" class="lt-flash__icon" />
      <div class="lt-flash__body">
        <p :if={@title} class="lt-flash__title">{@title}</p>
        <p>{msg}</p>
      </div>
      <button type="button" class="lt-flash__close" aria-label={gettext("close")}>
        <.icon name="x-mark" class="lt-flash__close-icon" />
      </button>
    </div>
    """
  end

  @doc """
  Renders a button with navigation support.
  """
  attr :rest, :global, include: ~w(href navigate patch method download name value disabled)
  attr :type, :string, default: "button"
  attr :class, :any, default: nil
  attr :variant, :string, values: ~w(primary ghost danger)
  attr :size, :string, values: ~w(sm default), default: "default"

  slot :inner_block, required: true

  def button(assigns) do
    ~H"""
    <button
      type={@type}
      class={[
        "lt-btn",
        @variant == "primary" && "lt-btn--primary",
        @variant == "ghost" && "lt-btn--ghost",
        @variant == "danger" && "lt-btn--danger",
        @size == "sm" && "lt-btn--sm",
        @class
      ]}
      {@rest}
    >
      {render_slot(@inner_block)}
    </button>
    """
  end

  @doc """
  Renders an input with label and error messages.
  """
  attr :field, Phoenix.HTML.FormField,
    doc: "a form field struct retrieved from the form, for example: @form[:email]"

  attr :type, :string, default: nil
  attr :errors, :list, default: []
  attr :checked, :boolean, doc: "the checked flag for checkbox inputs"
  attr :label, :string, default: nil
  attr :options, :list, default: [], doc: "options for select inputs, [label, value] pairs"
  attr :class, :any, default: nil
  attr :rest, :global, include: ~w(disabled form name value min max step placeholder autocomplete)

  def input(assigns) do
    field = assigns[:field]
    type = assigns[:type] || (field && field.type) || "text"
    errors = assigns[:errors] ++ ((field && field.errors) || [])

    checked =
      if is_nil(assigns[:checked]), do: (field && field.value) || false, else: assigns[:checked]

    assigns =
      assigns
      |> assign(:type, type)
      |> assign(:field, field)
      |> assign(:id, field && field.id)
      |> assign(:name, field && field.name)
      |> assign(:value, field && field.value)
      |> assign(:checked, checked)
      |> assign(:invalid, errors != [])
      |> assign(
        :error_text,
        case errors do
          [error | _] -> translate_error(error)
          _ -> nil
        end
      )

    ~H"""
    <div class="lt-field">
      <label :if={@label} class="lt-field__label" for={@id}>{@label}</label>
      <%= case {@type, @invalid} do %>
        <% {"textarea", _} -> %>
          <textarea
            id={@id}
            name={@name}
            class={["lt-textarea", @invalid && "lt-textarea--error", @class]}
            {@rest}
          >{@value}</textarea>
        <% {"select", _} -> %>
          <select
            id={@id}
            name={@name}
            class={["lt-select", @invalid && "lt-select--error", @class]}
            {@rest}
          >
            <option
              :for={{label, value} <- @options}
              value={value}
              selected={to_string(value) == to_string(@value || "")}
            >
              {label}
            </option>
          </select>
        <% {"checkbox", _} -> %>
          <input
            type="checkbox"
            id={@id}
            name={@name}
            value="true"
            checked={@checked}
            class={["lt-input", @invalid && "lt-input--error", @class]}
            {@rest}
          />
          <%!-- Unchecked value, so an empty checkbox still submits false --%>
          <input type="hidden" name={@name} value="false" />
        <% {_, _} -> %>
          <input
            type={@type}
            id={@id}
            name={@name}
            value={@value}
            class={["lt-input", @invalid && "lt-input--error", @class]}
            {@rest}
          />
      <% end %>
      <p :if={@error_text} class="lt-field__error">{@error_text}</p>
    </div>
    """
  end

  @doc """
  Renders a header with title.
  """
  attr :class, :any, default: nil
  attr :subtitle, :string, default: nil

  slot :inner_block, required: true
  slot :actions

  def header(assigns) do
    ~H"""
    <header class={["lt-page-head", @class]}>
      <div>
        <h1>{render_slot(@inner_block)}</h1>
        <p :if={@subtitle != nil} class="lt-page-head__sub">{@subtitle}</p>
      </div>
      <div :if={@actions != []}>{render_slot(@actions)}</div>
    </header>
    """
  end

  @doc """
  Renders a simple form.
  """
  attr :for, :any, required: true, doc: "the data structure for the form"
  attr :as, :any, default: nil, doc: "the name of the form"
  attr :rest, :global, include: ~w(autocomplete phx-submit phx-change phx-reset name)

  slot :inner_block, required: true

  def simple_form(assigns) do
    ~H"""
    <.form for={@for} as={@as} {@rest}>
      <div class="lt-form-grid">
        {render_slot(@inner_block)}
      </div>
    </.form>
    """
  end

  attr :label, :string, required: true
  attr :value, :any, required: true
  attr :detail, :string, default: nil
  attr :variant, :string, default: nil

  def stat(assigns) do
    ~H"""
    <div class={["lt-stat", @variant && "lt-stat--#{@variant}"]} data-label={@label}>
      <span class="lt-stat__label">{@label}</span>
      <strong class="lt-stat__value">{@value}</strong>
      <span :if={@detail != nil} class="lt-stat__detail">{@detail}</span>
    </div>
    """
  end

  attr :label, :string, required: true
  attr :active, :boolean, default: false
  attr :value, :string, default: nil
  attr :phx_click, :string, required: true

  def chip(assigns) do
    ~H"""
    <button
      type="button"
      class={["lt-chip", @active && "is-active"]}
      phx-click={@phx_click}
      phx-value-value={@value}
    >
      {@label}
    </button>
    """
  end

  attr :percent, :float, required: true
  attr :variant, :string, default: nil

  def progress(assigns) do
    assigns = assign(assigns, :width, min(max(assigns.percent, 0.0), 100.0))

    ~H"""
    <div class="lt-progress">
      <div
        class={["lt-progress__bar", @variant && "lt-progress__bar--#{@variant}"]}
        style={"width: #{Float.round(@width, 1)}%"}
      >
      </div>
    </div>
    """
  end

  def hide(js \\ %JS{}, selector) do
    JS.hide(js,
      to: selector,
      time: 200,
      transition: {"fade-out", "opacity-1", "opacity-0"}
    )
  end

  def show(js \\ %JS{}, selector) do
    JS.show(js,
      to: selector,
      time: 250,
      transition: {"fade-in", "opacity-0", "opacity-1"}
    )
  end

  def translate_error({msg, opts}) do
    if count = opts[:count] do
      Gettext.dngettext(LifeTrackerWeb.Gettext, "errors", msg, msg, count, opts)
    else
      Gettext.dgettext(LifeTrackerWeb.Gettext, "errors", msg, opts)
    end
  end

  def translate_errors(errors, field) when is_list(errors) do
    for {^field, {msg, opts}} <- errors, do: translate_error({msg, opts})
  end
end
