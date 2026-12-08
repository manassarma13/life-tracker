defmodule LifeTrackerWeb.Api.Params do
  @moduledoc """
  Shared query-param parsing for the JSON API controllers. Every helper is
  total: unexpected or non-binary values fall back to a safe default instead
  of raising.
  """

  import Ecto.Changeset

  @max_limit 200

  def date_param(nil), do: Date.utc_today()

  def date_param(value) when is_binary(value) do
    case Date.from_iso8601(value) do
      {:ok, date} -> date
      _ -> Date.utc_today()
    end
  end

  def date_param(_value), do: Date.utc_today()

  def parse_int(nil, default), do: default

  def parse_int(value, default) when is_binary(value) do
    case Integer.parse(value) do
      {int, _} -> int
      :error -> default
    end
  end

  def parse_int(value, _default) when is_integer(value), do: value
  def parse_int(_value, default), do: default

  def clamp_limit(value) do
    value |> parse_int(100) |> min(@max_limit) |> max(1)
  end

  def maybe(_key, nil), do: []
  def maybe(key, value), do: [{key, value}]

  def errors_json(changeset) do
    traverse_errors(changeset, fn {msg, opts} ->
      Enum.reduce(opts, msg, fn {key, value}, acc ->
        String.replace(acc, "%{#{key}}", to_string(value))
      end)
    end)
  end
end
