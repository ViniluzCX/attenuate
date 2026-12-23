defmodule AttenuateWeb.AuthorizationLogTest do
  # Not async: the level of the logger is global.
  use AttenuateWeb.ConnCase, async: false

  import Attenuate.AuthorizationFixtures
  import ExUnit.CaptureLog

  @moduletag :capture_log

  setup do
    level = Logger.level()
    Logger.configure(level: :debug)
    on_exit(fn -> Logger.configure(level: level) end)

    chain()
  end

  test "the token is not logged", %{conn: conn, token: token} do
    log =
      capture_log(fn ->
        conn
        |> put_req_header("authorization", "Bearer " <> token)
        |> post(~p"/api/authorizations/verify", params("token-sent-in-the-body"))
        |> json_response(200)
      end)

    assert log =~ ~s("token" => "[FILTERED]")
    refute log =~ token
    refute log =~ "token-sent-in-the-body"
  end
end
