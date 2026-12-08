defmodule LifeTrackerWeb.RegisterLive do
  use LifeTrackerWeb, :live_view

  alias LifeTracker.Accounts

  @impl true
  def mount(_params, _session, socket) do
    {:ok, assign(socket, form: to_form(Accounts.change_user(%Accounts.User{})))}
  end

  @impl true
  def handle_event("validate", %{"user" => params}, socket) do
    changeset =
      %Accounts.User{}
      |> Accounts.change_user(params)
      |> Map.put(:action, :validate)

    {:noreply, assign(socket, form: to_form(changeset))}
  end

  @impl true
  def handle_event("save", %{"user" => params}, socket) do
    case Accounts.register_user(params) do
      {:ok, user} ->
        {:noreply,
         socket
         |> put_flash(:info, "Account created for #{user.email}.")
         |> redirect(to: ~p"/login")}

      {:error, changeset} ->
        {:noreply, assign(socket, form: to_form(changeset))}
    end
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope}>
      <div class="lt-auth" id="register-page">
        <h1 class="lt-auth__title">Create your account</h1>
        <p class="lt-auth__sub">Track meals, training, work, and play in one place.</p>

        <.form for={@form} id="register-form" phx-change="validate" phx-submit="save">
          <.input field={@form[:email]} type="email" label="Email" />
          <.input field={@form[:password]} type="password" label="Password" />
          <.input
            field={@form[:password_confirmation]}
            type="password"
            label="Confirm password"
          />
          <div class="lt-auth__actions">
            <button type="submit" class="lt-btn lt-btn--primary" id="register-submit">
              Create account
            </button>
            <.link navigate={~p"/login"} class="lt-btn lt-btn--ghost">Sign in instead</.link>
          </div>
        </.form>
      </div>
    </Layouts.app>
    """
  end
end
