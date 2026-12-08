defmodule LifeTrackerWeb.Auth do
  @moduledoc """
  Session-backed authentication plugs plus LiveView `on_mount` callbacks.

  The user id lives in the Phoenix session; every request resolves it into a
  `LifeTracker.Scope` assigned as `current_scope`, which is what the contexts
  and `<Layouts.app>` expect.
  """

  import Plug.Conn
  import Phoenix.Controller

  alias LifeTracker.Accounts
  alias LifeTracker.Scope
  use Phoenix.VerifiedRoutes, endpoint: LifeTrackerWeb.Endpoint, router: LifeTrackerWeb.Router

  @behaviour Plug

  @session_key "user_id"

  @impl true
  def init(opts), do: opts

  @impl true
  def call(conn, fun) when is_atom(fun), do: apply(__MODULE__, fun, [conn, []])

  def read_user_session(conn, _opts) do
    case get_session(conn, @session_key) do
      nil ->
        conn

      id ->
        case Accounts.lookup_user(id) do
          nil -> clear_user_session(conn)
          user -> assign(conn, :current_scope, Scope.for_user(user))
        end
    end
  end

  def require_user(conn, _opts) do
    if conn.assigns[:current_scope] do
      conn
    else
      conn
      |> put_flash(:error, "You must be logged in to access this page.")
      |> redirect(to: ~p"/login")
      |> halt()
    end
  end

  def redirect_if_user_is_authenticated(conn, _opts) do
    if conn.assigns[:current_scope] do
      conn
      |> redirect(to: ~p"/")
      |> halt()
    else
      conn
    end
  end

  def put_user_session(conn, user) do
    conn
    |> configure_session(renew: true)
    |> put_session(@session_key, user.id)
  end

  def clear_user_session(conn) do
    conn
    |> Plug.Conn.clear_session()
    |> configure_session(drop: true)
  end

  def on_mount(:authenticated, _params, session, socket) do
    case session[@session_key] do
      nil ->
        {:halt, Phoenix.LiveView.redirect(socket, to: ~p"/login")}

      id ->
        case Accounts.lookup_user(id) do
          nil -> {:halt, Phoenix.LiveView.redirect(socket, to: ~p"/login")}
          user -> {:cont, Phoenix.Component.assign(socket, :current_scope, Scope.for_user(user))}
        end
    end
  end

  def on_mount(:guest, _params, session, socket) do
    case session[@session_key] do
      nil -> {:cont, Phoenix.Component.assign(socket, :current_scope, nil)}
      _id -> {:halt, Phoenix.LiveView.redirect(socket, to: ~p"/")}
    end
  end
end
