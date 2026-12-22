defmodule AttenuateWeb.DashboardLocaleController do
  @moduledoc """
  Stores the chosen language and goes back to the screen it was chosen on. A
  LiveView cannot write the session, hence a full request.
  """

  use AttenuateWeb, :controller

  alias AttenuateWeb.DashboardLocale

  @default_return_to "/dashboard/decisions"

  def update(conn, params) do
    conn
    |> store_locale(params["locale"])
    |> redirect(to: dashboard_path(params["return_to"]))
  end

  defp store_locale(conn, locale) do
    case locale in DashboardLocale.locales() do
      true -> put_session(conn, DashboardLocale.session_key(), locale)
      false -> conn
    end
  end

  # Only a path of the dashboard, so that this is not an open redirect.
  defp dashboard_path("/dashboard" <> rest = path) do
    case dashboard_rest?(rest) and not String.contains?(path, ["//", "\\"]) and
           not String.match?(path, ~r/[[:cntrl:]]/) do
      true -> path
      false -> @default_return_to
    end
  end

  defp dashboard_path(_path), do: @default_return_to

  # "/dashboardx" is another path.
  defp dashboard_rest?(""), do: true
  defp dashboard_rest?("/" <> _rest), do: true
  defp dashboard_rest?("?" <> _rest), do: true
  defp dashboard_rest?(_rest), do: false
end
