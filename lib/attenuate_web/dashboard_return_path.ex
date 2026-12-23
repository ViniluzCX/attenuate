defmodule AttenuateWeb.DashboardReturnPath do
  @moduledoc """
  Where to go back to after choosing a language. Only a path of the dashboard, so
  that this is not an open redirect.
  """

  @default_return_to "/dashboard/decisions"

  @spec call(term()) :: String.t()
  def call("/dashboard" <> rest = path), do: keep_dashboard_path(path, rest)
  def call(_path), do: @default_return_to

  defp keep_dashboard_path(path, rest) do
    case dashboard_rest?(rest) and not String.contains?(path, ["//", "\\"]) and
           not String.match?(path, ~r/[[:cntrl:]]/) do
      true -> path
      false -> @default_return_to
    end
  end

  # "/dashboardx" is another path.
  defp dashboard_rest?(""), do: true
  defp dashboard_rest?("/" <> _rest), do: true
  defp dashboard_rest?("?" <> _rest), do: true
  defp dashboard_rest?(_rest), do: false
end
