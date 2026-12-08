defmodule LifeTrackerWeb.LoginLive do
  use LifeTrackerWeb, :live_view

  @impl true
  def mount(_params, _session, socket) do
    {:ok, assign(socket, form: to_form(%{"email" => "", "password" => ""}, as: "user"))}
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope}>
      <div class="lt-auth" id="login-page">
        <h1 class="lt-auth__title">Sign in</h1>
        <p class="lt-auth__sub">Your data is scoped to this account.</p>

        <.form for={@form} id="login-form" method="post" action={~p"/login"}>
          <input type="hidden" name="_csrf_token" value={Plug.CSRFProtection.get_csrf_token()} />
          <.input field={@form[:email]} type="email" label="Email" />
          <.input field={@form[:password]} type="password" label="Password" />
          <div class="lt-auth__actions">
            <button type="submit" class="lt-btn lt-btn--primary" id="login-submit">
              Sign in
            </button>
            <.link navigate={~p"/register"} class="lt-btn lt-btn--ghost">Create account</.link>
          </div>
        </.form>
      </div>
    </Layouts.app>
    """
  end
end
