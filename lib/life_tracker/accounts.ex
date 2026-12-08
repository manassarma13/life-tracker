defmodule LifeTracker.Accounts do
  @moduledoc """
  Accounts context: registration, credential verification and password
  management. Passwords are stored as PBKDF2-HMAC-SHA256 with a per-user salt
  using OTP's `:crypto.pbkdf2_hmac/5`, so no extra dependency is required.
  """

  import Ecto.Query, warn: false

  alias LifeTracker.Accounts.User
  alias LifeTracker.Repo

  @iterations 100_000
  @key_len 32

  def register_user(attrs) do
    %User{}
    |> User.registration_changeset(attrs)
    |> put_password_hash()
    |> Repo.insert()
  end

  def get_user!(id), do: Repo.get!(User, id)

  @doc "Fetch a user without raising, so stale session ids cannot crash a request."
  def lookup_user(id), do: Repo.get(User, id)

  @doc "Every registered user, used by the reminder scheduler."
  def list_users, do: Repo.all(from(u in User, order_by: u.id))

  def get_user_by_email(email) when is_binary(email) do
    Repo.get_by(User, email: String.downcase(email))
  end

  # Constant work whether or not the email exists, so timing does not leak
  # which accounts are registered.
  @dummy_hash "AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=:AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA="

  def get_user_by_email_and_password(email, password)
      when is_binary(email) and is_binary(password) do
    user = get_user_by_email(email)

    if verify_password(password, (user && user.password_hash) || @dummy_hash) do
      user
    else
      nil
    end
  end

  def update_email(%User{} = user, attrs) do
    user
    |> User.email_changeset(attrs)
    |> Repo.update()
  end

  def update_password(%User{} = user, attrs) do
    user
    |> User.password_changeset(attrs)
    |> put_password_hash()
    |> Repo.update()
  end

  def change_user(%User{} = user, attrs \\ %{}) do
    User.registration_changeset(user, attrs)
  end

  @doc "Changeset for a password change (no hash applied here)."
  def change_password(%User{} = user, attrs \\ %{}) do
    User.password_changeset(user, attrs)
  end

  defp put_password_hash(changeset) do
    case Ecto.Changeset.get_change(changeset, :password) do
      nil -> changeset
      password -> Ecto.Changeset.put_change(changeset, :password_hash, hash_password(password))
    end
  end

  defp hash_password(password) do
    salt = :crypto.strong_rand_bytes(16)
    hash = :crypto.pbkdf2_hmac(:sha256, password, salt, @iterations, @key_len)

    Base.encode64(salt) <> ":" <> Base.encode64(hash)
  end

  defp verify_password(_password, nil), do: false

  defp verify_password(password, stored) do
    case String.split(stored, ":", parts: 2) do
      [salt_b64, hash_b64] ->
        with {:ok, salt} <- Base.decode64(salt_b64),
             {:ok, hash} <- Base.decode64(hash_b64) do
          candidate = :crypto.pbkdf2_hmac(:sha256, password, salt, @iterations, byte_size(hash))
          Plug.Crypto.secure_compare(hash, candidate)
        else
          _ -> false
        end

      _ ->
        false
    end
  end
end
