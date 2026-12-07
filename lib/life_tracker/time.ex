defmodule LifeTracker.Time do
  @moduledoc """
  Day and week windows for queries. Defaults to UTC; pass a timezone when the
  user's local day matters (e.g. "Europe/Berlin").
  """

  @default_tz "Etc/UTC"

  def day_window(date, tz \\ @default_tz) do
    {:ok, start} = DateTime.new(date, ~T[00:00:00], tz)
    {:ok, stop} = DateTime.new(date, ~T[23:59:59.999999], tz)
    {start, stop}
  end

  @doc "Monday..Sunday week containing `date`."
  def week_window(date, tz \\ @default_tz) do
    offset = String.to_integer(Calendar.strftime(date, "%u")) - 1
    start = Date.add(date, -offset)
    stop = Date.add(date, 6 - offset)

    {start, stop, elem(day_window(start, tz), 0), elem(day_window(stop, tz), 1)}
  end
end
