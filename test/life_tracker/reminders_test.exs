defmodule LifeTracker.RemindersTest do
  use LifeTrackerWeb.DataCase, async: true

  import Swoosh.TestAssertions

  alias LifeTracker.Scope
  alias LifeTracker.{Chores, Events, Meetings, Reminders}

  setup do
    user = LifeTrackerWeb.DataCase.register_user()
    scope = LifeTrackerWeb.DataCase.scope_for(user)
    Events.subscribe("reminders", Scope.user_id(scope))
    Application.put_env(:swoosh, :shared_test_process, self())
    {:ok, user: user, scope: scope}
  end

  test "digests overdue chores and meetings starting soon", %{user: user, scope: scope} do
    past = DateTime.add(DateTime.utc_now(), -1, :hour)
    soon = DateTime.add(DateTime.utc_now(), 1, :hour)

    {:ok, chore} =
      Chores.create_chore(scope, %{title: "Deep clean kitchen", frequency: "weekly", due_at: past})

    {:ok, meeting} = Meetings.create_meeting(scope, %{title: "Roadmap sync", meeting_at: soon})

    name = unique_name()
    pid = start_supervised!({Reminders, name: name, interval: :timer.hours(1)})
    Ecto.Adapters.SQL.Sandbox.allow(LifeTracker.Repo, self(), pid)
    user_id = user.id

    assert {:ok, delivered} = Reminders.check_now(name)
    assert length(delivered) == 2

    assert_receive {:reminder, ^user_id, %{kind: "overdue chores", count: 1}}
    assert_receive {:reminder, ^user_id, %{kind: "upcoming meetings", count: 1}}

    assert_email_sent(subject: "overdue chores: 1", to: user.email)
    assert_email_sent(subject: "upcoming meetings: 1")

    assert chore.status == "pending"
    assert meeting.status == "scheduled"
  end

  test "an unchanged digest is not re-sent on later cycles", %{scope: scope} do
    past = DateTime.add(DateTime.utc_now(), -1, :hour)

    {:ok, _chore} =
      Chores.create_chore(scope, %{title: "Deep clean kitchen", frequency: "weekly", due_at: past})

    name = unique_name()
    pid = start_supervised!({Reminders, name: name, interval: :timer.hours(1)})
    Ecto.Adapters.SQL.Sandbox.allow(LifeTracker.Repo, self(), pid)

    assert {:ok, delivered} = Reminders.check_now(name)
    assert delivered == ["overdue chores"]

    assert {:ok, []} = Reminders.check_now(name)
    # assert_email_sent defaults to exactly one matching email
    assert_email_sent(subject: "overdue chores: 1")
  end

  test "sends nothing when there is nothing due", %{scope: scope} do
    later = DateTime.add(DateTime.utc_now(), 1, :hour)

    {:ok, _chore} =
      Chores.create_chore(scope, %{title: "Water plants", frequency: "weekly", due_at: later})

    name = unique_name()
    pid = start_supervised!({Reminders, name: name, interval: :timer.hours(1)})
    Ecto.Adapters.SQL.Sandbox.allow(LifeTracker.Repo, self(), pid)

    assert {:ok, []} = Reminders.check_now(name)
    refute_receive {:reminder, _user_id, _summary}
  end

  test "a second user's reminders never reach the first user", %{scope: scope, user: user} do
    other = LifeTrackerWeb.DataCase.register_user()
    other_scope = LifeTrackerWeb.DataCase.scope_for(other)
    Events.subscribe("reminders", other.id)
    past = DateTime.add(DateTime.utc_now(), -1, :hour)

    {:ok, _} = Chores.create_chore(scope, %{title: "Mine", frequency: "weekly", due_at: past})

    {:ok, _} =
      Chores.create_chore(other_scope, %{title: "Theirs", frequency: "weekly", due_at: past})

    name = unique_name()
    pid = start_supervised!({Reminders, name: name, interval: :timer.hours(1)})
    Ecto.Adapters.SQL.Sandbox.allow(LifeTracker.Repo, self(), pid)
    user_id = user.id
    other_id = other.id

    assert {:ok, delivered} = Reminders.check_now(name)
    assert length(delivered) == 2

    assert_receive {:reminder, ^user_id, %{kind: "overdue chores", count: 1, body: mine_body}}
    assert_receive {:reminder, ^other_id, %{kind: "overdue chores", count: 1, body: theirs_body}}
    refute_receive {:reminder, _, _}

    assert mine_body == "Overdue chores\nMine"
    assert theirs_body == "Overdue chores\nTheirs"

    assert_email_sent(
      subject: "overdue chores: 1",
      to: user.email,
      text_body: "Overdue chores\nMine"
    )

    assert_email_sent(
      subject: "overdue chores: 1",
      to: other.email,
      text_body: "Overdue chores\nTheirs"
    )
  end

  defp unique_name, do: String.to_atom("reminders_#{System.unique_integer([:positive])}")
end
