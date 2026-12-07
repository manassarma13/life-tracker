defmodule LifeTrackerWeb.Router do
  use LifeTrackerWeb, :router

  pipeline :browser do
    plug :accepts, ["html"]
    plug :fetch_session
    plug :fetch_live_flash
    plug :put_root_layout, html: {LifeTrackerWeb.Layouts, :root}
    plug :protect_from_forgery
    plug :put_secure_browser_headers
    plug LifeTrackerWeb.Auth, :read_user_session
  end

  pipeline :require_auth do
    plug LifeTrackerWeb.Auth, :require_user
  end

  pipeline :guest_auth do
    plug LifeTrackerWeb.Auth, :redirect_if_user_is_authenticated
  end

  pipeline :api do
    plug :accepts, ["json"]
    plug LifeTrackerWeb.Api.ScopeAuth
  end

  scope "/", LifeTrackerWeb do
    pipe_through [:browser, :guest_auth]

    live_session :guest, on_mount: [{LifeTrackerWeb.Auth, :guest}] do
      live "/register", RegisterLive, :new
      live "/login", LoginLive, :new
      post "/login", SessionController, :create
    end
  end

  scope "/", LifeTrackerWeb do
    pipe_through [:browser, :require_auth]

    live_session :authenticated, on_mount: [{LifeTrackerWeb.Auth, :authenticated}] do
      live "/", DashboardLive
      live "/meals", MealsLive
      live "/diet/goals", DietGoalsLive
      live "/workouts", WorkoutsLive
      live "/vitals", VitalsLive
      live "/office", OfficeLive
      live "/meetings", MeetingsLive
      live "/chores", ChoresLive
      live "/music", MusicLive
      live "/gaming", GamingLive
      live "/settings", SettingsLive, :edit
    end

    post "/logout", SessionController, :delete
  end

  scope "/api", LifeTrackerWeb.Api do
    pipe_through :api

    get "/overview", DashboardController, :show
    get "/meals", MealController, :index
    post "/meals", MealController, :create
    get "/workouts", WorkoutController, :index
    post "/workouts", WorkoutController, :create
  end

  # Enable LiveDashboard and Swoosh mailbox preview in development
  if Application.compile_env(:life_tracker, :dev_routes) do
    import Phoenix.LiveDashboard.Router

    scope "/dev" do
      pipe_through [:browser, :require_auth]

      live_dashboard "/dashboard", metrics: LifeTrackerWeb.Telemetry
      forward "/mailbox", Plug.Swoosh.MailboxPreview
    end
  end
end
