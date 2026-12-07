import Ecto.Query, warn: false

alias LifeTracker.Repo
alias LifeTracker.{Accounts, Chores, DietGoals, Gaming, Meetings, Office, Scope, Vitals, Workouts}
alias LifeTracker.Meals
alias LifeTracker.Music

today = Date.utc_today()

at = fn day, hour ->
  DateTime.new(Date.add(today, -day), Time.new!(hour, 0, 0), "Etc/UTC") |> elem(1)
end

Repo.delete_all(Gaming.Session)
Repo.delete_all(Music.Track)
Repo.delete_all(Chores.Chore)
Repo.delete_all(Meetings.Meeting)
Repo.delete_all(Office.Project)
Repo.delete_all(Vitals.Vital)
Repo.delete_all(Workouts.Workout)
Repo.delete_all(DietGoals.Goal)
Repo.delete_all(Meals.Meal)
Repo.delete_all(Accounts.User)

email = "demo@example.com"
password = "demo-password-long"

{:ok, user} =
  Accounts.register_user(%{
    email: email,
    password: password,
    password_confirmation: password
  })

scope = Scope.for_user(user)

meal_foods = [
  {"Oats & berries", "breakfast", 420, 14.0, 62.0, 9.0},
  {"Chicken salad", "lunch", 540, 38.0, 24.0, 22.0},
  {"Pasta pomodoro", "dinner", 610, 21.0, 88.0, 18.0},
  {"Greek yogurt", "snack", 180, 17.0, 12.0, 5.0},
  {"Rice & tofu", "dinner", 560, 26.0, 74.0, 14.0},
  {"Turkey wrap", "lunch", 470, 30.0, 40.0, 16.0}
]

for day <- 0..13, hour <- [8, 12, 18, 21] do
  {food, type, kcal, protein, carbs, fat} =
    Enum.at(meal_foods, rem(day + hour, length(meal_foods)))

  {:ok, _} =
    Meals.create_meal(scope, %{
      name: "#{food} #{day}d",
      food: food,
      meal_type: type,
      calories: kcal + rem(day * 7, 60),
      protein_g: protein,
      carbs_g: carbs,
      fat_g: fat,
      eaten_at: at.(day, hour),
      notes: "Logged from history"
    })
end

for {name, metric, target, unit, period} <- [
      {"Daily calories", "calories", 2200.0, "kcal", "daily"},
      {"Protein intake", "protein", 95.0, "g", "daily"},
      {"Weekly carbs", "carbs", 450.0, "g", "weekly"},
      {"Fat ceiling", "fat", 70.0, "g", "daily"}
    ] do
  {:ok, _} =
    DietGoals.create_goal(scope, %{
      name: name,
      metric: metric,
      target: target,
      unit: unit,
      period: period,
      start_date: Date.add(today, -13),
      end_date: Date.add(today, 14),
      active: true
    })
end

workouts = [
  {"Push day", "strength", 45, "high", 320, "chest"},
  {"Pull day", "strength", 40, "moderate", 280, "back"},
  {"Leg day", "strength", 50, "high", 380, "legs"},
  {"Zone 2 run", "cardio", 35, "moderate", 300, "full body"},
  {"Mobility flow", "mobility", 20, "low", 90, "spine"},
  {"Pool laps", "swimming", 30, "moderate", 260, "full body"}
]

for day <- 0..13 do
  {name, discipline, duration, intensity, burned, muscle} =
    Enum.at(workouts, rem(day, length(workouts)))

  unless rem(day, 3) == 2 do
    {:ok, _} =
      Workouts.create_workout(scope, %{
        name: "#{name} #{day}d",
        discipline: discipline,
        duration_min: duration,
        intensity: intensity,
        calories_burned: burned,
        muscle_group: muscle,
        workout_at: at.(day, 7),
        notes: "Feeling good"
      })
  end
end

for day <- 0..13 do
  {:ok, _} =
    Vitals.create_vital(scope, %{
      metric: "weight",
      value: 78.4 - day * 0.06,
      unit: "kg",
      taken_at: at.(day, 7)
    })

  {:ok, _} =
    Vitals.create_vital(scope, %{
      metric: "resting_hr",
      value: 62 + rem(day, 5),
      unit: "bpm",
      taken_at: at.(day, 7)
    })

  {:ok, _} =
    Vitals.create_vital(scope, %{
      metric: "sleep_hours",
      value: 6.4 + rem(day, 4) * 0.4,
      unit: "h",
      taken_at: at.(day, 23)
    })

  {:ok, _} =
    Vitals.create_vital(scope, %{
      metric: "steps",
      value: 6000 + day * 220,
      unit: "steps",
      taken_at: at.(day, 22)
    })
end

for {name, status, priority, due_days, hours} <- [
      {"Q3 roadmap", "in_progress", "high", 3, 12.5},
      {"Billing migration", "blocked", "high", -2, 8.0},
      {"Design system audit", "todo", "medium", 10, 0.0},
      {"Support macros", "done", "low", -6, 6.5},
      {"Data export tool", "in_progress", "medium", 7, 4.0}
    ] do
  {:ok, _} =
    Office.create_project(scope, %{
      name: name,
      description: "Seeded office project",
      status: status,
      priority: priority,
      due_date: Date.add(today, due_days),
      hours_logged: hours
    })
end

for day <- 0..6 do
  {:ok, _} =
    Meetings.create_meeting(scope, %{
      title: "Sync #{day}d",
      agenda: "Status, blockers, next steps",
      outcome: if(rem(day, 2) == 0, do: "Decisions recorded", else: nil),
      attendees: ["Ana", "Rui", "Sam"],
      location: "Room 2 / Meet",
      duration_min: 30 + rem(day, 3) * 10,
      status: if(day == 0, do: "scheduled", else: "completed"),
      meeting_at: at.(day, 10)
    })
end

for {title, area, frequency, duration} <- [
      {"Kitchen deep clean", "Kitchen", "weekly", 35},
      {"Laundry", "Bedroom", "weekly", 40},
      {"Trash out", "Hallway", "weekly", 10},
      {"Bathroom wipe-down", "Bathroom", "daily", 12},
      {"Water plants", "Living room", "weekly", 8},
      {"Desk tidy", "Office corner", "as_needed", 15}
    ] do
  {:ok, chore} =
    Chores.create_chore(scope, %{
      title: title,
      area: area,
      frequency: frequency,
      duration_min: duration,
      recurring: frequency != "as_needed",
      status: "pending",
      due_at: at.(rem(duration, 4), 9)
    })

  if rem(duration, 3) == 0 do
    {:ok, _} = Chores.complete_chore(scope, chore, at.(0, 9))
  end
end

tracks = [
  {"Night Drive", "Kaveh", "synthwave", 244, 5},
  {"Low Tide", "Nala", "jazz", 312, 4},
  {"Static Bloom", "Corvid", "electronic", 208, 3},
  {"Paper Boats", "Isla", "folk", 265, 4},
  {"Long Loop", "Meridian", "ambient", 380, 2}
]

for day <- 0..9 do
  {title, artist, genre, secs, rating} = Enum.at(tracks, rem(day, length(tracks)))

  {:ok, _} =
    Music.create_track(scope, %{
      title: "#{title} #{day}d",
      artist: artist,
      album: "Seeded EP",
      genre: genre,
      duration_sec: secs,
      rating: rating,
      play_count: 2 + rem(day, 6),
      favorite: rating >= 4,
      listened_at: at.(day, 19)
    })
end

sessions = [
  {"Balatro", "pc", 45, "win", 1800},
  {"Celeste", "console", 30, "loss", 0},
  {"Slay the Spire", "handheld", 25, "draw", 900},
  {"Tetris Effect", "console", 20, "win", 4200},
  {"Mini Metro", "pc", 35, "none", nil}
]

for day <- 0..8 do
  {game, platform, duration, outcome, score} = Enum.at(sessions, rem(day, length(sessions)))

  {:ok, _} =
    Gaming.create_session(scope, %{
      game: game,
      platform: platform,
      duration_min: duration,
      outcome: outcome,
      score: score,
      session_at: at.(day, 21),
      notes: "Seeded session"
    })
end

IO.puts("Seeded 14 days of LifeTracker data for #{email} (password: #{password})")
