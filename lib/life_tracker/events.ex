defmodule LifeTracker.Events do
  @moduledoc """
  PubSub fan-out for the tracking contexts. Topics are scoped per user
  (`"meals:1"`), so one user's writes never refresh another user's views.
  """

  alias LifeTracker.PubSub

  def topics,
    do:
      ~w(meals diet_goals workouts vitals projects meetings chores tracks game_sessions reminders)

  @doc "Topic name for `topic` scoped to a single user."
  def topic_for(topic, user_id), do: "#{topic}:#{user_id}"

  def subscribe(topic, user_id),
    do: Phoenix.PubSub.subscribe(PubSub, topic_for(topic, user_id))

  @doc "Subscribe to every context topic for `user_id` (used by the dashboard)."
  def subscribe_all(user_id), do: Enum.each(topics(), &subscribe(&1, user_id))

  def broadcast(topic, user_id, action, item),
    do:
      Phoenix.PubSub.broadcast(PubSub, topic_for(topic, user_id), {:changed, topic, action, item})

  @doc "Broadcast a reminder digest for `user_id` on that user's reminders topic."
  def broadcast_reminder(user_id, summary),
    do:
      Phoenix.PubSub.broadcast(
        PubSub,
        topic_for("reminders", user_id),
        {:reminder, user_id, summary}
      )
end
