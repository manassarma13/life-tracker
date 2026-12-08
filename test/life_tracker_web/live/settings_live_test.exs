defmodule LifeTrackerWeb.SettingsLiveTest do
  use LifeTrackerWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  alias LifeTracker.Accounts

  setup %{conn: conn} do
    password = "super-long-password-1"

    {:ok, user} =
      Accounts.register_user(%{
        email: "settings@example.com",
        password: password,
        password_confirmation: password
      })

    %{user: user, password: password, conn: log_in_user(conn, user)}
  end

  test "renders the account forms", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/settings")

    assert has_element?(view, "#settings-page")
    assert has_element?(view, "#email-form")
    assert has_element?(view, "#email-submit")
    assert has_element?(view, "#password-form")
    assert has_element?(view, "#password-submit")
    assert has_element?(view, "#logout-form")
  end

  test "updates the email with the current password", %{
    conn: conn,
    user: user,
    password: password
  } do
    {:ok, view, _html} = live(conn, ~p"/settings")

    view
    |> form("#email-form", email: %{email: "renamed@example.com"}, current_password: password)
    |> render_submit()

    assert Accounts.get_user!(user.id).email == "renamed@example.com"
    assert has_element?(view, "#email-form input[value='renamed@example.com']")
  end

  test "rejects an email change with the wrong password", %{conn: conn, user: user} do
    {:ok, view, _html} = live(conn, ~p"/settings")

    html =
      view
      |> form("#email-form",
        email: %{email: "steal@example.com"},
        current_password: "not-the-password"
      )
      |> render_submit()

    assert html =~ "Current password is incorrect."
    assert Accounts.get_user!(user.id).email == "settings@example.com"
  end

  test "updates the password", %{conn: conn, user: user, password: password} do
    {:ok, view, _html} = live(conn, ~p"/settings")

    view
    |> form("#password-form",
      password: %{password: "brand-new-password-2", password_confirmation: "brand-new-password-2"},
      current_password: password
    )
    |> render_submit()

    assert Accounts.get_user_by_email_and_password(user.email, "brand-new-password-2")
    assert is_nil(Accounts.get_user_by_email_and_password(user.email, password))
  end

  test "rejects a password change with the wrong current password", %{
    conn: conn,
    user: user,
    password: password
  } do
    {:ok, view, _html} = live(conn, ~p"/settings")

    html =
      view
      |> form("#password-form",
        password: %{
          password: "brand-new-password-2",
          password_confirmation: "brand-new-password-2"
        },
        current_password: "not-the-password"
      )
      |> render_submit()

    assert html =~ "Current password is incorrect."
    assert Accounts.get_user_by_email_and_password(user.email, password)
  end

  test "rejects a password change whose confirmation does not match", %{
    conn: conn,
    user: user,
    password: password
  } do
    {:ok, view, _html} = live(conn, ~p"/settings")

    html =
      view
      |> form("#password-form",
        password: %{password: "brand-new-password-2", password_confirmation: "something-else-2"},
        current_password: password
      )
      |> render_submit()

    assert html =~ "does not match password"
    assert Accounts.get_user_by_email_and_password(user.email, password)
  end
end
