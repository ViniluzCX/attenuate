defmodule AttenuateWeb.DashboardCredentials do
  @moduledoc """
  The credentials of the dashboard and their fingerprint, which the session
  keeps so that it stops being valid when they change.
  """

  @spec basic_auth_options() :: [username: String.t(), password: String.t()]
  def basic_auth_options do
    [
      username: Application.fetch_env!(:attenuate, :dashboard_username),
      password: Application.fetch_env!(:attenuate, :dashboard_password)
    ]
  end

  # Keyed by the server's secret: the session cookie can be read by its holder.
  @spec fingerprint() :: binary()
  def fingerprint do
    [username: username, password: password] = basic_auth_options()
    endpoint = Application.fetch_env!(:attenuate, AttenuateWeb.Endpoint)

    :crypto.mac(:hmac, :sha256, endpoint[:secret_key_base], [username, ":", password])
  end
end
