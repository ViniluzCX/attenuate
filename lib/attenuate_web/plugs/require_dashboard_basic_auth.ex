defmodule AttenuateWeb.Plugs.RequireDashboardBasicAuth do
  @moduledoc """
  HTTP Basic authentication of the dashboard. It marks the session for the
  LiveView connection, which does not go through this plug, and removes the
  header so that the password cannot show up in a later error report.
  """

  @behaviour Plug

  import Plug.Conn

  alias AttenuateWeb.DashboardCredentials

  @impl Plug
  def init(options), do: options

  @impl Plug
  def call(conn, _options) do
    conn
    |> ask_for_credentials()
    |> mark_session()
  end

  defp ask_for_credentials(conn),
    do: Plug.BasicAuth.basic_auth(conn, DashboardCredentials.basic_auth_options())

  defp mark_session(%{halted: true} = conn), do: conn

  defp mark_session(conn) do
    conn
    |> put_session(:dashboard_credentials, DashboardCredentials.fingerprint())
    |> delete_req_header("authorization")
  end
end
