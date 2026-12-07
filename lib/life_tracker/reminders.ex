defmodule LifeTracker.Reminders do
  @moduledoc """
  Scheduled reminder loop. Every `:interval` it walks every user's data and
  sends a short digest of overdue chores plus meetings starting in the next
  `:lookahead_hours`, then broadcasts `{:reminder, user_id, summary}` on the
  `"reminders"` PubSub topic so open LiveViews can react without polling.

  A digest is sent at most once per `{user_id, kind}` per cycle, so a user is
  not spammed by the same reminder twice within one run.
  """

  use GenServer

  alias LifeTracker.Accounts
  alias LifeTracker.Chores
  alias LifeTracker.Events
  alias LifeTracker.Meetings
  alias LifeTracker.Scope

  import Swoosh.Email

  @default_interval :timer.minutes(10)
  @default_lookahead_hours 24

  def start_link(opts \\ []) do
    name = Keyword.get(opts, :name, __MODULE__)
    GenServer.start_link(__MODULE__, opts, name: name)
  end

  @doc "Run a reminder pass immediately, in the caller's process queue."
  def check_now(name \\ __MODULE__), do: GenServer.call(name, :check)

  @impl true
  def init(opts) do
    interval = Keyword.get(opts, :interval, @default_interval)
    lookahead = Keyword.get(opts, :lookahead_hours, @default_lookahead_hours)
    schedule(interval)
    {:ok, %{interval: interval, lookahead: lookahead}}
  end

  @impl true
  def handle_info(:check, state) do
    deliver_all(state)
    schedule(state.interval)
    {:noreply, state}
  end

  @impl true
  def handle_call(:check, _from, state) do
    delivered = deliver_all(state)
    {:reply, {:ok, delivered}, state}
  end

  defp schedule(interval), do: Process.send_after(self(), :check, interval)

  defp deliver_all(state) do
    now = DateTime.utc_now()

    Accounts.list_users()
    |> Enum.flat_map(fn user -> reminders_for_user(user, state.lookahead, now) end)
  end

  defp reminders_for_user(user, lookahead_hours, now) do
    scope = Scope.for_user(user)
    stop = DateTime.add(now, lookahead_hours, :hour)

    overdue = Chores.overdue_chores(Chores.list_chores(scope))
    upcoming = Meetings.upcoming_meetings(scope, 5) |> Enum.filter(&(&1.meeting_at <= stop))

    [
      maybe_deliver(user, "overdue chores", overdue, fn items ->
        digest("Overdue chores", Enum.map(items, & &1.title))
      end),
      maybe_deliver(user, "upcoming meetings", upcoming, fn items ->
        digest(
          "Meetings coming up",
          Enum.map(items, &"#{&1.title} @ #{DateTime.to_string(&1.meeting_at)}")
        )
      end)
    ]
    |> Enum.filter(& &1)
  end

  defp maybe_deliver(_user, _kind, [], _fun), do: false

  defp maybe_deliver(user, kind, items, fun) do
    body = fun.(items)
    subject = "#{kind}: #{length(items)}"

    case deliver_email(user, subject, body) do
      {:ok, _} ->
        Events.broadcast_reminder(user.id, %{kind: kind, count: length(items), body: body})
        true

      {:error, _} ->
        false
    end
  end

  defp digest(title, lines) do
    [title | lines] |> Enum.join("\n")
  end

  defp deliver_email(user, subject, body) do
    new()
    |> to(user.email)
    |> from({"LifeTracker", "reminders@lifetracker.local"})
    |> subject(subject)
    |> text_body(body)
    |> LifeTracker.Mailer.deliver()
  end
end
