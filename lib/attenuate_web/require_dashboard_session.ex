defmodule AttenuateWeb.RequireDashboardSession do
  @moduledoc """
  Lets a LiveView mount only with a session marked by the Basic authentication
  of the current credentials.
  """

  import Phoenix.LiveView, only: [redirect: 2]

  alias AttenuateWeb.DashboardCredentials

  def on_mount(:default, _params, session, socket) do
    session
    |> marked_with_current_credentials?()
    |> continue_or_redirect(socket)
  end

  defp marked_with_current_credentials?(%{"dashboard_credentials" => fingerprint}),
    do: Plug.Crypto.secure_compare(fingerprint, DashboardCredentials.fingerprint())

  defp marked_with_current_credentials?(_session), do: false

  defp continue_or_redirect(true, socket), do: {:cont, socket}

  # A full request, so that the browser asks for the credentials again.
  defp continue_or_redirect(false, socket),
    do: {:halt, redirect(socket, to: "/dashboard/decisions")}
end
