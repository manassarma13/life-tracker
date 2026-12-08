defmodule LifeTracker.Reminders do
  @moduledoc """
  Scheduled reminder loop. Every `:interval` it walks every user's data and
  sends a short digest of overdue chores plus meetings starting in the next
  `:lookahead_hours`, then broadcasts `{:reminder, user_id, summary}` on the
  `"reminders"` PubSub topic so open LiveViews can react without polling.

  A digest is sent at most once per `{user_id, kind}` while its content is
  unchanged, so the same reminder is not re-emailed on every cycle. A changed
  digest (new or resolved items) is sent again.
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
    {:ok, %{interval: interval, lookahead: lookahead, sent: %{}}}
  end

  @impl true
  def handle_info(:check, state) do
    {_delivered, sent} = deliver_all(state)
    schedule(state.interval)
    {:noreply, %{state | sent: sent}}
  end

  @impl true
  def handle_call(:check, _from, state) do
    {delivered, sent} = deliver_all(state)
    {:reply, {:ok, delivered}, %{state | sent: sent}}
  end

  defp schedule(interval), do: Process.send_after(self(), :check, interval)

  defp deliver_all(state) do
    now = DateTime.utc_now()

    Enum.reduce(Accounts.list_users(), {[], state.sent}, fn user, {delivered, sent} ->
      {user_delivered, sent} = reminders_for_user(user, state.lookahead, now, sent)
      {delivered ++ user_delivered, sent}
    end)
  end

  defp reminders_for_user(user, lookahead_hours, now, sent) do
    scope = Scope.for_user(user)
    stop = DateTime.add(now, lookahead_hours, :hour)

    overdue = Chores.overdue_chores(Chores.list_chores(scope))

    upcoming =
      Meetings.upcoming_meetings(scope, 5)
      |> Enum.filter(&(DateTime.compare(&1.meeting_at, stop) != :gt))

    Enum.reduce(
      [
        {"overdue chores", overdue,
         fn items -> digest("Overdue chores", Enum.map(items, & &1.title)) end},
        {"upcoming meetings", upcoming,
         fn items ->
           digest(
             "Meetings coming up",
             Enum.map(items, &"#{&1.title} @ #{DateTime.to_string(&1.meeting_at)}")
           )
         end}
      ],
      {[], sent},
      fn {kind, items, fun}, {delivered, sent} ->
        case maybe_deliver(user, kind, items, fun, sent) do
          {:sent, _body, sent} -> {[kind | delivered], sent}
          {:unchanged, sent} -> {delivered, sent}
          {:empty, sent} -> {delivered, Map.delete(sent, {user.id, kind})}
          {:failed, sent} -> {delivered, sent}
        end
      end
    )
  end

  defp maybe_deliver(user, kind, items, fun, sent) do
    key = {user.id, kind}
    body = fun.(items)

    cond do
      items == [] ->
        {:empty, sent}

      Map.get(sent, key) == body ->
        {:unchanged, sent}

      true ->
        case deliver_email(user, "#{kind}: #{length(items)}", body) do
          {:ok, _} ->
            Events.broadcast_reminder(user.id, %{kind: kind, count: length(items), body: body})
            {:sent, body, Map.put(sent, key, body)}

          {:error, _} ->
            {:failed, sent}
        end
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
