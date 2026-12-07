defmodule LifeTrackerWeb.RegistrationLiveTest do
  use LifeTrackerWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  alias LifeTracker.Accounts

  test "registers a user and redirects to the login page", %{conn: conn} do
    email = "new-user@example.com"
    password = "super-long-password-1"

    {:ok, view, _html} = live(conn, ~p"/register")

    assert has_element?(view, "#register-page")
    assert has_element?(view, "#register-form")
    assert has_element?(view, "#register-submit")

    view
    |> form("#register-form",
      user: %{
        email: email,
        password: password,
        password_confirmation: password
      }
    )
    |> render_submit()

    assert_redirect(view, ~p"/login")
    assert Accounts.get_user_by_email_and_password(email, password)
  end

  test "shows validation errors without creating a user", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/register")

    html =
      view
      |> form("#register-form", user: %{email: "not-an-email", password: "short"})
      |> render_change()

    assert html =~ "must have the @ sign and no spaces"
    assert html =~ "should be at least 12 character(s)"
    assert Accounts.list_users() == []
  end
end
