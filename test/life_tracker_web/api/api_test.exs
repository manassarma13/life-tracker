defmodule LifeTrackerWeb.ApiTest do
  use LifeTrackerWeb.ConnCase, async: true

  alias LifeTracker.Meals

  @today Date.utc_today()

  setup %{conn: conn} do
    password = "super-long-password-1"

    {:ok, user} =
      LifeTracker.Accounts.register_user(%{
        email: "api@example.com",
        password: password,
        password_confirmation: password
      })

    basic = Base.encode64("#{user.email}:#{password}")

    %{user: user, scope: LifeTracker.Scope.for_user(user), conn: conn, basic: basic}
  end

  defp auth(conn, basic), do: Plug.Conn.put_req_header(conn, "authorization", "Basic #{basic}")

  test "rejects requests without credentials", %{conn: conn} do
    conn = get(conn, ~p"/api/overview")

    assert conn.status == 401
    assert conn.resp_headers |> List.keyfind("www-authenticate", 0) |> elem(1) =~ "Basic realm"
  end

  test "rejects bad credentials", %{conn: conn} do
    conn = auth(conn, Base.encode64("api@example.com:wrong-password-long"))

    assert get(conn, ~p"/api/overview").status == 401
  end

  test "returns today's overview for the authenticated user", %{
    conn: conn,
    scope: scope,
    basic: basic
  } do
    {:ok, _} =
      Meals.create_meal(scope, %{
        name: "Oats bowl",
        food: "oats, banana",
        meal_type: "breakfast",
        calories: 420,
        protein_g: 18.0,
        carbs_g: 60.0,
        fat_g: 9.0,
        eaten_at: DateTime.new!(@today, ~T[08:00:00], "Etc/UTC")
      })

    conn = conn |> auth(basic) |> get(~p"/api/overview")

    assert conn.status == 200
    body = Jason.decode!(conn.resp_body)
    assert body["date"] == Date.to_iso8601(@today)
    assert body["meal_count"] == 1
    assert body["calories"] == 420
  end

  test "creates a meal and lists it back", %{conn: conn, basic: basic} do
    conn =
      conn
      |> auth(basic)
      |> post(~p"/api/meals", %{
        "name" => "Post workout shake",
        "food" => "whey, banana",
        "meal_type" => "snack",
        "calories" => 300,
        "eaten_at" => DateTime.to_iso8601(DateTime.new!(@today, ~T[19:00:00], "Etc/UTC"))
      })

    assert conn.status == 201
    assert Jason.decode!(conn.resp_body)["item"]["name"] == "Post workout shake"

    conn = build_conn() |> auth(basic) |> get(~p"/api/meals?date=#{Date.to_iso8601(@today)}")

    assert Jason.decode!(conn.resp_body)["totals"]["calories"] == 300
  end

  test "rejects invalid meal params", %{conn: conn, basic: basic} do
    conn = conn |> auth(basic) |> post(~p"/api/meals", %{"food" => "mystery"})

    assert conn.status == 422
    assert Jason.decode!(conn.resp_body)["errors"]["name"]
  end

  test "another user's data is not visible", %{conn: conn, basic: basic} do
    other = LifeTrackerWeb.DataCase.register_user()

    {:ok, _} =
      Meals.create_meal(LifeTracker.Scope.for_user(other), %{
        name: "Someone else's lunch",
        food: "rice",
        meal_type: "lunch",
        calories: 800,
        eaten_at: DateTime.new!(@today, ~T[12:00:00], "Etc/UTC")
      })

    conn = conn |> auth(basic) |> get(~p"/api/overview")

    assert Jason.decode!(conn.resp_body)["meal_count"] == 0
  end
end
