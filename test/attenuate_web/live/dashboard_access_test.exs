defmodule AttenuateWeb.DashboardAccessTest do
  # Not async: the password is changed in the application environment.
  use AttenuateWeb.ConnCase, async: false

  import Attenuate.DecisionFixtures
  import Phoenix.LiveViewTest

  @paths ["/dashboard/decisions", "/dashboard/decisions/00000000-0000-0000-0000-000000000000"]

  test "every route asks for the credentials", %{conn: conn} do
    username = Application.fetch_env!(:attenuate, :dashboard_username)
    wrong = Plug.BasicAuth.encode_basic_auth(username, String.duplicate("x", 64))

    for path <- @paths,
        conn <- [conn, put_req_header(conn, "authorization", wrong)] do
      conn = get(conn, path)

      assert conn.status == 401
      assert [_] = get_resp_header(conn, "www-authenticate")
      refute conn.resp_body =~ "Authorization decisions"
    end
  end

  test "the password does not stay on the accepted request", %{conn: conn} do
    conn = conn |> with_dashboard_credentials() |> get(~p"/dashboard/decisions")

    assert conn.status == 200
    assert get_req_header(conn, "authorization") == []
  end

  test "a session stops working when the password changes", %{conn: conn} do
    conn = conn |> with_dashboard_credentials() |> get(~p"/dashboard/decisions")

    password = Application.fetch_env!(:attenuate, :dashboard_password)
    on_exit(fn -> Application.put_env(:attenuate, :dashboard_password, password) end)
    Application.put_env(:attenuate, :dashboard_password, String.duplicate("y", 64))

    assert {:error, {:redirect, %{to: "/dashboard/decisions"}}} = live(conn)
  end

  test "the scripts of the page are served", %{conn: conn} do
    for path <- [
          "/assets/phoenix/phoenix.min.js",
          "/assets/phoenix_live_view/phoenix_live_view.min.js",
          "/assets/dashboard.js",
          "/assets/dashboard.css"
        ] do
      assert get(conn, path).status == 200, path
    end
  end
end
