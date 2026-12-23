defmodule AttenuateWeb.DashboardLocaleController do
  @moduledoc """
  Stores the chosen language and goes back to the screen it was chosen on. A
  LiveView cannot write the session, hence a full request.
  """

  use AttenuateWeb, :controller

  alias AttenuateWeb.{DashboardLocale, DashboardReturnPath}

  def update(conn, params) do
    conn
    |> DashboardLocale.store_in_session(params["locale"])
    |> redirect(to: DashboardReturnPath.call(params["return_to"]))
  end
end
