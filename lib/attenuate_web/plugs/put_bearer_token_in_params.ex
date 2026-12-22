defmodule AttenuateWeb.Plugs.PutBearerTokenInParams do
  @moduledoc """
  Puts the token of `Authorization: Bearer <token>` in the `"token"` param,
  replacing whatever the body sent there. Without the header the token is empty,
  which verification denies.
  """

  @behaviour Plug

  import Plug.Conn

  @impl Plug
  def init(options), do: options

  @impl Plug
  def call(conn, _options) do
    conn
    |> read_bearer_token()
    |> put_token_in_params(conn)
  end

  defp read_bearer_token(conn) do
    case get_req_header(conn, "authorization") do
      ["Bearer " <> token] -> token
      _ -> ""
    end
  end

  defp put_token_in_params(token, conn),
    do: %{conn | params: Map.put(conn.params, "token", token)}
end
