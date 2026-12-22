defmodule AttenuateWeb.SetDashboardLiveLocale do
  @moduledoc """
  Sets the language of a LiveView from the session, and keeps the path on screen
  in `current_path`, for the language links to come back to.
  """

  import Phoenix.Component, only: [assign: 3]
  import Phoenix.LiveView, only: [attach_hook: 4]

  alias AttenuateWeb.DashboardLocale

  def on_mount(:default, _params, session, socket),
    do: {:cont, socket |> set_locale(session) |> attach_current_path_hook()}

  defp set_locale(socket, session) do
    :ok = DashboardLocale.put(session[DashboardLocale.session_key()])
    socket
  end

  defp attach_current_path_hook(socket),
    do: attach_hook(socket, :current_path, :handle_params, &assign_current_path/3)

  defp assign_current_path(_params, uri, socket),
    do: {:cont, assign_path_with_query(socket, uri)}

  defp assign_path_with_query(socket, uri),
    do: assign(socket, :current_path, path_with_query(URI.parse(uri)))

  defp path_with_query(%URI{path: path, query: nil}), do: path
  defp path_with_query(%URI{path: path, query: query}), do: path <> "?" <> query
end
