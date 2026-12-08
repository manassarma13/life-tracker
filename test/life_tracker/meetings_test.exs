defmodule LifeTracker.MeetingsTest do
  use LifeTrackerWeb.DataCase, async: true

  alias LifeTracker.Scope
  alias LifeTracker.Events
  alias LifeTracker.Meetings
  alias LifeTracker.Meetings.Meeting

  @today Date.utc_today()
  @base DateTime.utc_now() |> DateTime.truncate(:second)

  defp meeting_attrs(overrides \\ %{}) do
    Map.merge(
      %{
        title: "Sprint planning",
        agenda: "Scope the billing rewrite",
        attendees: ["Asha", "Ravi"],
        location: "Room 3",
        duration_min: 45,
        status: "scheduled",
        meeting_at: DateTime.new!(@today, ~T[10:00:00], "Etc/UTC")
      },
      Map.new(overrides)
    )
  end

  defp scope do
    LifeTrackerWeb.DataCase.scope_for(LifeTrackerWeb.DataCase.register_user())
  end

  defp at(hour), do: DateTime.add(@base, hour * 3600, :second)

  describe "meetings" do
    test "create_meeting/2 with valid data creates a meeting" do
      assert {:ok, meeting} = Meetings.create_meeting(scope(), meeting_attrs())
      assert meeting.title == "Sprint planning"
      assert meeting.attendees == ["Asha", "Ravi"]
      assert meeting.status == "scheduled"
    end

    test "create_meeting/2 stamps the row with the scope's user" do
      s = scope()
      {:ok, meeting} = Meetings.create_meeting(s, meeting_attrs())
      assert meeting.user_id == s.user.id
    end

    test "create_meeting/2 defaults duration and status" do
      {:ok, meeting} =
        Meetings.create_meeting(scope(), %{
          title: "Standup",
          meeting_at: DateTime.new!(@today, ~T[09:30:00], "Etc/UTC")
        })

      assert meeting.duration_min == 30
      assert meeting.status == "scheduled"
      assert meeting.attendees == []
    end

    test "create_meeting/2 requires title and time, defaults duration and status" do
      assert {:error, changeset} = Meetings.create_meeting(scope(), %{})
      assert errors_on(changeset) |> Map.keys() |> Enum.sort() == [:meeting_at, :title]
    end

    test "create_meeting/2 rejects unknown status and out-of-range duration" do
      s = scope()

      assert {:error, changeset} = Meetings.create_meeting(s, meeting_attrs(status: "postponed"))
      assert "is invalid" in errors_on(changeset).status

      assert {:error, changeset} = Meetings.create_meeting(s, meeting_attrs(duration_min: 0))
      assert "must be greater than 0" in errors_on(changeset).duration_min
    end

    test "attendees are trimmed" do
      {:ok, meeting} =
        Meetings.create_meeting(scope(), meeting_attrs(attendees: ["  Asha ", "Ravi  "]))

      assert meeting.attendees == ["Asha", "Ravi"]
    end

    test "mark_meeting/3 records outcomes" do
      s = scope()
      {:ok, meeting} = Meetings.create_meeting(s, meeting_attrs())
      assert {:ok, completed} = Meetings.mark_meeting(s, meeting, "completed")
      assert completed.status == "completed"
      assert {:ok, cancelled} = Meetings.mark_meeting(s, completed, "cancelled")
      assert cancelled.status == "cancelled"
    end

    test "delete_meeting/2 removes the meeting" do
      s = scope()
      {:ok, meeting} = Meetings.create_meeting(s, meeting_attrs())
      assert {:ok, _} = Meetings.delete_meeting(s, meeting)
      assert Meetings.list_meetings(s) == []
    end

    test "change_meeting/2 returns a changeset and takes no scope" do
      {:ok, meeting} = Meetings.create_meeting(scope(), meeting_attrs())
      assert %Ecto.Changeset{} = Meetings.change_meeting(meeting, %{outcome: "Ship on Friday"})
    end
  end

  describe "list_meetings/2" do
    test "filters by date and status" do
      s = scope()
      yesterday = Date.add(@today, -1)
      {:ok, _} = Meetings.create_meeting(s, meeting_attrs())

      {:ok, _} =
        Meetings.create_meeting(
          s,
          meeting_attrs(
            title: "Retro",
            meeting_at: DateTime.new!(yesterday, ~T[16:00:00], "Etc/UTC")
          )
        )

      assert [%{title: "Sprint planning"}] = Meetings.list_meetings(s, date: @today)
      assert [%{title: "Retro"}] = Meetings.list_meetings(s, date: yesterday)
      assert length(Meetings.list_meetings(s)) == 2

      {:ok, done} =
        Meetings.create_meeting(s, meeting_attrs(title: "Review", status: "completed"))

      assert [%{title: "Review"}] = Meetings.list_meetings(s, status: "completed")

      assert Enum.map(Meetings.list_meetings(s, status: "scheduled"), & &1.title) |> Enum.sort() ==
               ["Retro", "Sprint planning"]

      assert done.status == "completed"
    end

    test "orders newest first" do
      s = scope()

      {:ok, _} =
        Meetings.create_meeting(
          s,
          meeting_attrs(
            title: "Early",
            meeting_at: DateTime.new!(@today, ~T[09:00:00], "Etc/UTC")
          )
        )

      {:ok, _} =
        Meetings.create_meeting(
          s,
          meeting_attrs(title: "Late", meeting_at: DateTime.new!(@today, ~T[17:00:00], "Etc/UTC"))
        )

      assert Enum.map(Meetings.list_meetings(s, date: @today), & &1.title) == ["Late", "Early"]
    end
  end

  describe "upcoming_meetings/2" do
    test "returns scheduled future meetings oldest first, limited" do
      s = scope()
      {:ok, soon} = Meetings.create_meeting(s, meeting_attrs(title: "Soon", meeting_at: at(1)))
      {:ok, later} = Meetings.create_meeting(s, meeting_attrs(title: "Later", meeting_at: at(3)))
      {:ok, last} = Meetings.create_meeting(s, meeting_attrs(title: "Last", meeting_at: at(6)))

      {:ok, _} =
        Meetings.create_meeting(
          s,
          meeting_attrs(title: "Past", meeting_at: DateTime.add(@base, -3600, :second))
        )

      {:ok, _} =
        Meetings.create_meeting(
          s,
          meeting_attrs(title: "Cancelled", meeting_at: at(2), status: "cancelled")
        )

      assert Meetings.upcoming_meetings(s) == [soon, later, last]
      assert Meetings.upcoming_meetings(s, 2) == [soon, later]
    end
  end

  describe "day stats" do
    test "day_stats/2 counts meetings and minutes for one day" do
      s = scope()
      {:ok, _} = Meetings.create_meeting(s, meeting_attrs(duration_min: 45))

      {:ok, _} =
        Meetings.create_meeting(
          s,
          meeting_attrs(
            title: "Retro",
            duration_min: 30,
            meeting_at: DateTime.new!(@today, ~T[16:00:00], "Etc/UTC")
          )
        )

      {:ok, _} =
        Meetings.create_meeting(
          s,
          meeting_attrs(
            title: "Retro",
            duration_min: 60,
            meeting_at: DateTime.new!(Date.add(@today, -1), ~T[11:00:00], "Etc/UTC")
          )
        )

      assert Meetings.day_stats(s, @today) == %{count: 2, minutes: 75}
      assert Meetings.day_stats(s, Date.add(@today, -1)) == %{count: 1, minutes: 60}
      assert Meetings.day_stats(s, Date.add(@today, 1)) == %{count: 0, minutes: 0}
    end

    test "minutes_for_day/2 sums durations in SQL" do
      s = scope()
      {:ok, _} = Meetings.create_meeting(s, meeting_attrs(duration_min: 45))

      {:ok, _} =
        Meetings.create_meeting(
          s,
          meeting_attrs(
            title: "Retro",
            duration_min: 30,
            meeting_at: DateTime.new!(@today, ~T[16:00:00], "Etc/UTC")
          )
        )

      assert Meetings.minutes_for_day(s, @today) == 75
      assert Meetings.minutes_for_day(s, Date.add(@today, 1)) == 0
    end

    test "total_minutes/1 takes a list and sums durations" do
      meetings = [%Meeting{duration_min: 30}, %Meeting{duration_min: 45}]
      assert Meetings.total_minutes(meetings) == 75
      assert Meetings.total_minutes([]) == 0
    end
  end

  describe "tenancy" do
    test "another user's meetings never appear in lists or stats" do
      s = scope()
      other = scope()

      {:ok, mine} = Meetings.create_meeting(s, meeting_attrs())
      {:ok, theirs} = Meetings.create_meeting(other, meeting_attrs(title: "Private sync"))
      future = DateTime.new!(@today, ~T[23:59:00], "Etc/UTC")

      {:ok, upcoming} =
        Meetings.create_meeting(s, meeting_attrs(title: "Retro", meeting_at: future))

      assert Meetings.list_meetings(s) == [upcoming, mine]
      assert Meetings.list_meetings(s, date: @today) == [upcoming, mine]
      assert Meetings.day_stats(s, @today) == %{count: 2, minutes: 90}
      assert Meetings.minutes_for_day(s, @today) == 90
      assert Meetings.upcoming_meetings(s, 10) == [upcoming]

      assert Meetings.list_meetings(other) == [theirs]
      assert Meetings.day_stats(other, @today) == %{count: 1, minutes: 45}
    end

    test "another user's meeting raises on get, update, and delete" do
      s = scope()
      other = scope()
      {:ok, theirs} = Meetings.create_meeting(other, meeting_attrs())

      assert_raise Ecto.NoResultsError, fn ->
        Meetings.get_meeting!(s, theirs.id)
      end

      assert_raise RuntimeError, "row does not belong to the current user", fn ->
        Meetings.update_meeting(s, theirs, %{title: "Hijacked"})
      end

      assert_raise RuntimeError, "row does not belong to the current user", fn ->
        Meetings.delete_meeting(s, theirs)
      end

      assert Meetings.get_meeting!(other, theirs.id).title == "Sprint planning"
    end
  end

  describe "realtime" do
    test "create_meeting/2 broadcasts a created event" do
      s = scope()
      Events.subscribe("meetings", Scope.user_id(s))

      {:ok, meeting} = Meetings.create_meeting(s, meeting_attrs())

      assert_receive {:changed, "meetings", :created, ^meeting}
    end

    test "mark_meeting/3 and delete_meeting/2 broadcast updated and deleted events" do
      s = scope()
      Events.subscribe("meetings", Scope.user_id(s))

      {:ok, meeting} = Meetings.create_meeting(s, meeting_attrs())
      {:ok, completed} = Meetings.mark_meeting(s, meeting, "completed")

      assert_receive {:changed, "meetings", :updated, ^completed}

      {:ok, deleted} = Meetings.delete_meeting(s, completed)

      assert_receive {:changed, "meetings", :deleted, ^deleted}
    end
  end
end
