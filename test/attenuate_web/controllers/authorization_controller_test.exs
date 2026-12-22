defmodule AttenuateWeb.AuthorizationControllerTest do
  # Not async: the Redis outage is set in the application environment.
  use AttenuateWeb.ConnCase, async: false

  import Attenuate.AuthorizationFixtures

  @moduletag :capture_log

  setup do
    chain()
  end

  defp verify(conn, token, amount \\ 15_000) do
    conn
    |> put_req_header("authorization", "Bearer " <> token)
    |> post(~p"/api/authorizations/verify", Map.delete(params(token, amount), "token"))
  end

  test "200 with the decision", %{conn: conn, token: token} do
    assert %{
             "authorization_result" => "accepted",
             "granted_capability" => %{"can" => "transfer", "with" => "pix://accounts/123"}
           } = conn |> verify(token) |> json_response(200)
  end

  test "403 with the reason and the link index", %{conn: conn, token: token} do
    assert conn |> verify(token, 30_000) |> json_response(403) == %{
             "authorization_result" => "denied",
             "denial_reason" => "caveat_not_satisfied",
             "failed_link_index" => 1
           }
  end

  test "403 without the Authorization header, even with a token in the body", %{
    conn: conn,
    token: token
  } do
    conn = post(conn, ~p"/api/authorizations/verify", params(token))

    assert %{"denial_reason" => "malformed_token", "failed_link_index" => nil} =
             json_response(conn, 403)
  end

  test "400 when the body is not a request", %{conn: conn} do
    conn = post(conn, ~p"/api/authorizations/verify", %{"requested_action" => "transfer"})

    assert %{"denial_reason" => "invalid_request"} = json_response(conn, 400)
  end

  test "200 with Redis down and Postgres answering", %{conn: conn, token: token} do
    stop_redis()

    assert conn |> verify(token) |> json_response(200)
  end

  test "503 with both stores down", %{conn: conn, token: token} do
    stop_redis()
    stop_postgres()

    assert conn |> verify(token) |> json_response(503) == %{
             "authorization_result" => "denied",
             "denial_reason" => "revocation_store_unavailable",
             "failed_link_index" => nil
           }
  end
end
