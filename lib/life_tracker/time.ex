defmodule LifeTracker.Time do
  @moduledoc """
  Day and week windows for queries. Defaults to UTC; pass a timezone when the
  user's local day matters (e.g. "Europe/Berlin").
  """

  @default_tz "Etc/UTC"

  @doc """
  Returns `{start, stop}` covering `date`. Named timezones require a
  `TimeZoneDatabase` (tzdata); without one only `"Etc/UTC"` is valid, so an
  unknown zone raises instead of silently producing a bad window.
  """
  def day_window(date, tz \\ @default_tz) do
    with {:ok, start} <- DateTime.new(date, ~T[00:00:00], tz),
         {:ok, stop} <- DateTime.new(date, ~T[23:59:59.999999], tz) do
      {start, stop}
    else
      # A DST fold widens the window to the full day rather than raising.
      {:ambiguous, first, second} ->
        {first, second}

      {:invalid_timezone, zone} ->
        raise ArgumentError,
              "unknown timezone #{inspect(zone)}: named zones require tzdata, use \"Etc/UTC\""
    end
  end

  @doc "Monday..Sunday week containing `date`."
  def week_window(date, tz \\ @default_tz) do
    offset = Date.day_of_week(date) - 1
    start = Date.add(date, -offset)
    stop = Date.add(date, 6 - offset)

    {start, stop, elem(day_window(start, tz), 0), elem(day_window(stop, tz), 1)}
  end
end
