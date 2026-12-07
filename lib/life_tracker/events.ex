defmodule LifeTracker.Events do
  @moduledoc """
  PubSub fan-out for the tracking contexts. Every write broadcasts on its
  context topic so open LiveViews refresh without polling.
  """

  alias LifeTracker.PubSub

  def topics,
    do:
      ~w(meals diet_goals workouts vitals projects meetings chores tracks game_sessions reminders)

  def subscribe(topic), do: Phoenix.PubSub.subscribe(PubSub, topic)

  @doc "Subscribe to every context topic (used by the dashboard)."
  def subscribe_all, do: Enum.each(topics(), &subscribe/1)

  def broadcast(topic, action, item),
    do: Phoenix.PubSub.broadcast(PubSub, topic, {:changed, topic, action, item})

  @doc "Broadcast a reminder digest for `user_id` on the 'reminders' topic."
  def broadcast_reminder(user_id, summary),
    do: Phoenix.PubSub.broadcast(PubSub, "reminders", {:reminder, user_id, summary})
end
