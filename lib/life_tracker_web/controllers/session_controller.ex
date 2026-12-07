defmodule LifeTrackerWeb.SessionController do
  use LifeTrackerWeb, :controller

  alias LifeTracker.Accounts
  alias LifeTrackerWeb.Auth

  def create(conn, %{"user" => user_params}) do
    case Accounts.get_user_by_email_and_password(user_params["email"], user_params["password"]) do
      nil ->
        conn
        |> put_flash(:error, "Invalid email or password.")
        |> redirect(to: ~p"/login")

      user ->
        conn
        |> Auth.put_user_session(user)
        |> redirect(to: ~p"/")
    end
  end

  def delete(conn, _params) do
    conn
    |> Auth.clear_user_session()
    |> put_flash(:info, "Signed out.")
    |> redirect(to: ~p"/login")
  end
end
