defmodule LifeTrackerWeb.SessionLiveTest do
  use LifeTrackerWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  alias LifeTracker.Accounts

  defp csrf_token(conn) do
    [_, token] = Regex.run(~r{name="_csrf_token" value="([^"]+)"}, conn.resp_body)
    token
  end

  setup %{conn: conn} do
    password = "super-long-password-1"

    {:ok, user} =
      Accounts.register_user(%{
        email: "signin@example.com",
        password: password,
        password_confirmation: password
      })

    %{user: user, password: password, conn: conn}
  end

  test "the login page renders its form", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/login")

    assert has_element?(view, "#login-page")
    assert has_element?(view, "#login-form")
    assert has_element?(view, "#login-submit")
  end

  test "signing in puts the session on the conn and lands on the dashboard", %{
    conn: conn,
    user: user,
    password: password
  } do
    conn = get(conn, ~p"/login")
    csrf = csrf_token(conn)

    conn =
      post(conn, ~p"/login", %{
        "_csrf_token" => csrf,
        "user" => %{"email" => user.email, "password" => password}
      })

    assert redirected_to(conn) == ~p"/"
    assert Plug.Conn.get_session(conn, "user_id") == user.id

    assert get(conn, ~p"/").resp_body =~ "Today"
  end

  test "invalid credentials keep the user out", %{conn: conn, user: user} do
    conn = get(conn, ~p"/login")
    csrf = csrf_token(conn)

    conn =
      post(conn, ~p"/login", %{
        "_csrf_token" => csrf,
        "user" => %{"email" => user.email, "password" => "wrong-password-long"}
      })

    assert redirected_to(conn) == ~p"/login"
    assert conn.assigns.flash["error"] =~ "Invalid email or password."
    assert redirected_to(get(conn, ~p"/")) == ~p"/login"
  end

  test "signing out clears the session", %{conn: conn, user: user, password: password} do
    conn = get(conn, ~p"/login")
    csrf = csrf_token(conn)

    conn =
      post(conn, ~p"/login", %{
        "_csrf_token" => csrf,
        "user" => %{"email" => user.email, "password" => password}
      })

    csrf = csrf_token(get(conn, ~p"/settings"))
    conn = post(conn, ~p"/logout", %{"_csrf_token" => csrf})

    assert redirected_to(conn) == ~p"/login"
    assert Plug.Conn.get_session(conn, "user_id") == nil
  end
end
