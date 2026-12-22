defmodule AttenuateWeb.DashboardLocale do
  @moduledoc """
  The language of the dashboard, kept in the session. Each process that renders
  has its own, so it is set both for the request and for the LiveView.
  """

  @locales ["en", "pt_BR"]

  @spec locales() :: [String.t()]
  def locales, do: @locales

  @doc "The key of the chosen language in the session."
  @spec session_key() :: String.t()
  def session_key, do: "dashboard_locale"

  @doc "Sets the language of the calling process. Unknown values are ignored."
  @spec put(term()) :: :ok
  def put(locale) when locale in @locales do
    Gettext.put_locale(AttenuateWeb.Gettext, locale)
    :ok
  end

  def put(_locale), do: :ok
end
