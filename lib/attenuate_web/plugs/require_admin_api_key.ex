defmodule AttenuateWeb.Plugs.RequireAdminApiKey do
  @moduledoc """
  Lets a request through only with `Authorization: Bearer <ADMIN_API_KEY>`.

  Every refusal is the same 401, whether the header is missing or the key is
  wrong. The header is removed from an accepted request, so that the key cannot
  show up in a later error report.
  """

  @behaviour Plug

  import Plug.Conn
  import Phoenix.Controller, only: [json: 2]

  @impl Plug
  def init(options), do: options

  @impl Plug
  def call(conn, _options) do
    conn
    |> read_authorization_header()
    |> admin_api_key?()
    |> let_through_or_refuse(conn)
  end

  defp read_authorization_header(conn), do: get_req_header(conn, "authorization")

  defp admin_api_key?(["Bearer " <> key]),
    do: Plug.Crypto.secure_compare(key, Application.fetch_env!(:attenuate, :admin_api_key))

  defp admin_api_key?(_headers), do: false

  defp let_through_or_refuse(true, conn), do: delete_req_header(conn, "authorization")

  defp let_through_or_refuse(false, conn) do
    conn
    |> put_resp_header("www-authenticate", "Bearer")
    |> put_status(:unauthorized)
    |> json(%{error: "unauthorized"})
    |> halt()
  end
end
