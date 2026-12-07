defmodule LifeTrackerWeb.Api.ScopeAuth do
  @moduledoc """
  HTTP Basic authentication for the JSON API. Credentials are the user's email
  and password; on success the request is assigned a `LifeTracker.Scope`.
  """

  import Plug.Conn

  alias LifeTracker.Accounts
  alias LifeTracker.Scope

  def init(opts), do: opts

  def call(conn, _opts) do
    case get_req_header(conn, "authorization") do
      ["Basic " <> encoded] -> authenticate(conn, encoded)
      _ -> unauthorized(conn)
    end
  end

  defp authenticate(conn, encoded) do
    with {:ok, decoded} <- Base.decode64(encoded),
         [email, password] <- String.split(decoded, ":", parts: 2),
         user <- Accounts.get_user_by_email_and_password(email, password),
         true <- not is_nil(user) do
      assign(conn, :current_scope, Scope.for_user(user))
    else
      _ -> unauthorized(conn)
    end
  end

  defp unauthorized(conn) do
    conn
    |> put_resp_header("www-authenticate", ~s(Basic realm="LifeTracker API"))
    |> send_resp(401, Jason.encode!(%{error: "unauthorized"}))
    |> halt()
  end
end
