defmodule AttenuateWeb.Plugs.SetDashboardLocale do
  @moduledoc "Renders the request in the language of the session."

  @behaviour Plug

  alias AttenuateWeb.DashboardLocale

  @impl Plug
  def init(options), do: options

  @impl Plug
  def call(conn, _options) do
    conn
    |> read_chosen_locale()
    |> set_locale(conn)
  end

  defp read_chosen_locale(conn),
    do: Plug.Conn.get_session(conn, DashboardLocale.session_key())

  defp set_locale(locale, conn) do
    :ok = DashboardLocale.put(locale)
    conn
  end
end
