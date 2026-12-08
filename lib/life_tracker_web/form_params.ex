defmodule LifeTrackerWeb.FormParams do
  @moduledoc """
  Helpers for normalizing form params coming from LiveView events.

  Checkbox inputs render a hidden fallback input (`value="false"`) so an
  unchecked box still submits, which means the same name can arrive twice and
  Plug collects it into a list. This collapses that into a single boolean.
  """

  def checkbox(params, field) do
    Map.put(params, field, checkbox_value(Map.get(params, field)))
  end

  defp checkbox_value(list) when is_list(list), do: Enum.any?(list, &(&1 == "true"))
  defp checkbox_value("true"), do: true
  defp checkbox_value(_), do: false
end
