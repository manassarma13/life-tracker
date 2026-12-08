defmodule LifeTrackerWeb.SettingsLive do
  use LifeTrackerWeb, :live_view

  alias LifeTracker.Accounts
  alias LifeTracker.Scope

  @impl true
  def mount(_params, _session, socket) do
    user = socket.assigns.current_scope.user

    {:ok,
     socket
     |> assign(:current_path, "/settings")
     |> assign(:email_form, to_form(Accounts.change_user(user), as: "email"))
     |> assign(:password_form, password_form(%{}, user))}
  end

  @impl true
  def handle_event("change_email", %{"email" => params, "current_password" => password}, socket) do
    user = socket.assigns.current_scope.user

    cond do
      is_nil(Accounts.get_user_by_email_and_password(user.email, password)) ->
        {:noreply,
         socket
         |> put_flash(:error, "Current password is incorrect.")
         |> assign(:email_form, to_form(params, as: "email"))}

      true ->
        case Accounts.update_email(user, %{email: params["email"]}) do
          {:ok, updated} ->
            {:noreply,
             socket
             |> put_flash(:info, "Email updated to #{updated.email}.")
             |> assign(:current_scope, Scope.for_user(updated))
             |> assign(:email_form, to_form(Accounts.change_user(updated), as: "email"))}

          {:error, changeset} ->
            {:noreply, assign(socket, :email_form, to_form(changeset, as: "email"))}
        end
    end
  end

  @impl true
  def handle_event(
        "change_password",
        %{"password" => params, "current_password" => password},
        socket
      ) do
    user = socket.assigns.current_scope.user

    cond do
      is_nil(Accounts.get_user_by_email_and_password(user.email, password)) ->
        {:noreply,
         socket
         |> put_flash(:error, "Current password is incorrect.")
         |> assign(:password_form, password_form(params, user))}

      true ->
        case Accounts.update_password(user, %{
               password: params["password"],
               password_confirmation: params["password_confirmation"]
             }) do
          {:ok, updated} ->
            {:noreply,
             socket
             |> put_flash(:info, "Password updated.")
             |> assign(:current_scope, Scope.for_user(updated))
             |> assign(:password_form, password_form(%{}, updated))}

          {:error, changeset} ->
            {:noreply, assign(socket, :password_form, to_form(changeset, as: "password"))}
        end
    end
  end

  defp password_form(%{} = params, user) do
    Accounts.change_password(user, %{
      password: params["password"] || "",
      password_confirmation: params["password_confirmation"] || ""
    })
    |> to_form(as: "password")
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope} current_path={@current_path}>
      <div class="lt-settings" id="settings-page">
        <h1 class="lt-page__title">Account settings</h1>

        <.form for={@email_form} id="email-form" phx-submit="change_email">
          <.input field={@email_form[:email]} type="email" label="Email" />
          <.input name="current_password" type="password" label="Current password" />
          <button type="submit" class="lt-btn lt-btn--primary" id="email-submit">
            Update email
          </button>
        </.form>

        <.form for={@password_form} id="password-form" phx-submit="change_password">
          <.input field={@password_form[:password]} type="password" label="New password" />
          <.input
            field={@password_form[:password_confirmation]}
            type="password"
            label="Confirm new password"
          />
          <.input name="current_password" type="password" label="Current password" />
          <button type="submit" class="lt-btn lt-btn--primary" id="password-submit">
            Update password
          </button>
        </.form>

        <form method="post" action={~p"/logout"} id="logout-form">
          <input type="hidden" name="_csrf_token" value={Plug.CSRFProtection.get_csrf_token()} />
          <button type="submit" class="lt-btn lt-btn--danger">Sign out</button>
        </form>
      </div>
    </Layouts.app>
    """
  end
end
