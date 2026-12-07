defmodule LifeTracker.Scope do
  @moduledoc """
  Per-user data boundary. Every context query takes a scope as its first
  argument so no query can read or write rows that belong to somebody else.
  """

  import Ecto.Query, warn: false

  defstruct [:user]

  @type t :: %__MODULE__{user: LifeTracker.Accounts.User.t()}

  def for_user(%LifeTracker.Accounts.User{} = user), do: %__MODULE__{user: user}

  def user_id(%__MODULE__{user: user}), do: user.id

  @doc "Restricts any single-source query to the rows owned by the scope."
  def restrict(query, %__MODULE__{} = scope) do
    where(query, [x], x.user_id == ^user_id(scope))
  end

  @doc "Raises unless the row belongs to the scope's user."
  def assert_owner(%{user_id: id}, %__MODULE__{} = scope) do
    if id == user_id(scope) do
      :ok
    else
      raise "row does not belong to the current user"
    end
  end
end
