defmodule LifeTrackerWeb.DataCase do
  @moduledoc """
  This module defines the setup for tests requiring
  access to the application's data layer.

  You may define functions here to be used as helpers in
  your tests.

  Finally, if the test case interacts with the database,
  we enable the SQL sandbox, so changes done to the database
  are reverted at the end of every test. If you are using
  PostgreSQL, you can even run database tests asynchronously
  by setting `use LifeTrackerWeb.DataCase, async: true`, although
  this option is not recommended for other databases.
  """

  use ExUnit.CaseTemplate

  using do
    quote do
      alias LifeTracker.Repo

      import Ecto
      import Ecto.Changeset
      import Ecto.Query
      import LifeTrackerWeb.DataCase
    end
  end

  setup tags do
    LifeTrackerWeb.DataCase.setup_sandbox(tags)
    :ok
  end

  @doc """
  Sets up the sandbox based on the test tags.
  """
  def setup_sandbox(tags) do
    pid = Ecto.Adapters.SQL.Sandbox.start_owner!(LifeTracker.Repo, shared: not tags[:async])
    on_exit(fn -> Ecto.Adapters.SQL.Sandbox.stop_owner(pid) end)
  end

  @doc """
  Registers a user and returns it. Emails/passwords are unique per call so
  tests can run async.
  """
  def register_user(email \\ unique_email()) do
    password = unique_password()

    {:ok, user} =
      LifeTracker.Accounts.register_user(%{
        email: email,
        password: password,
        password_confirmation: password
      })

    user
  end

  @doc "A scope for `user`, the first argument of every context function."
  def scope_for(user), do: LifeTracker.Scope.for_user(user)

  defp unique_email, do: "user#{System.unique_integer([:positive, :monotonic])}@example.com"
  defp unique_password, do: "password#{System.unique_integer([:positive])}xx-long"

  @doc """
  A helper that transforms changeset errors into a map of messages.

      assert {:error, changeset} = Accounts.create_user(%{password: "short"})
      assert "password is too short" in errors_on(changeset).password
      assert %{password: ["password is too short"]} = errors_on(changeset)

  """
  def errors_on(changeset) do
    Ecto.Changeset.traverse_errors(changeset, fn {message, opts} ->
      Regex.replace(~r"%{(\w+)}", message, fn _, key ->
        opts |> Keyword.get(String.to_existing_atom(key), key) |> to_string()
      end)
    end)
  end
end
