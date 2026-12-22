defmodule AttenuateWeb.Plugs.RequireAdminApiKeyTest do
  use AttenuateWeb.ConnCase, async: false

  @moduletag :capture_log

  @protected_paths ["/api/root-tokens", "/api/revocations"]

  setup do
    %{admin_api_key: Application.fetch_env!(:attenuate, :admin_api_key)}
  end

  # Empty params are refused by the controller with a 400: reaching it shows
  # that the plug let the request through.
  test "the right key reaches the controller, without the header", %{
    conn: conn,
    admin_api_key: admin_api_key
  } do
    for path <- @protected_paths do
      conn = post_with_authorization(conn, path, "Bearer " <> admin_api_key)

      assert conn.status == 400
      assert get_req_header(conn, "authorization") == []
    end
  end

  test "a wrong key is refused", %{conn: conn, admin_api_key: admin_api_key} do
    same_length = String.duplicate("x", byte_size(admin_api_key))

    for path <- @protected_paths,
        wrong <- [same_length, admin_api_key <> "x", String.slice(admin_api_key, 0..-2//1), ""] do
      conn |> post_with_authorization(path, "Bearer " <> wrong) |> assert_unauthorized()
    end
  end

  test "a request without the header is refused", %{conn: conn} do
    for path <- @protected_paths do
      conn |> post(path, %{}) |> assert_unauthorized()
    end
  end

  test "a malformed header is refused", %{conn: conn, admin_api_key: admin_api_key} do
    for path <- @protected_paths,
        header <- [
          admin_api_key,
          "bearer " <> admin_api_key,
          "Basic " <> admin_api_key,
          "Bearer  " <> admin_api_key,
          "Bearer " <> admin_api_key <> " ",
          "Bearer",
          ""
        ] do
      conn |> post_with_authorization(path, header) |> assert_unauthorized()
    end
  end

  test "a repeated header is refused", %{conn: conn, admin_api_key: admin_api_key} do
    header = {"authorization", "Bearer " <> admin_api_key}
    conn = %{conn | req_headers: [header, header]}

    for path <- @protected_paths do
      conn |> post(path, %{}) |> assert_unauthorized()
    end
  end

  test "/api/authorizations/verify needs no key", %{conn: conn} do
    conn = post(conn, ~p"/api/authorizations/verify", %{})

    assert %{"authorization_result" => "denied"} = json_response(conn, 400)
  end

  defp post_with_authorization(conn, path, header),
    do: conn |> put_req_header("authorization", header) |> post(path, %{})

  defp assert_unauthorized(conn) do
    assert json_response(conn, 401) == %{"error" => "unauthorized"}
    assert get_resp_header(conn, "www-authenticate") == ["Bearer"]
  end
end
