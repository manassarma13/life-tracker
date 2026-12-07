defmodule LifeTracker.Repo do
  use Ecto.Repo,
    otp_app: :life_tracker,
    adapter: Ecto.Adapters.Postgres
end
