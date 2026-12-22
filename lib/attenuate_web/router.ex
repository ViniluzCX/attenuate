defmodule AttenuateWeb.Router do
  use AttenuateWeb, :router

  pipeline :api do
    plug :accepts, ["json"]
  end

  pipeline :admin_api do
    plug AttenuateWeb.Plugs.RequireAdminApiKey
  end

  scope "/api", AttenuateWeb do
    pipe_through :api

    post "/authorizations/verify", AuthorizationController, :verify
  end

  scope "/api", AttenuateWeb do
    pipe_through [:api, :admin_api]

    # The API key authenticates an admin, not the identity in `revoked_by_did`,
    # which is still declared by the caller and not proven.
    post "/root-tokens", RootTokenController, :create
    post "/revocations", RevocationController, :create
  end

  # Enable LiveDashboard and Swoosh mailbox preview in development
  if Application.compile_env(:attenuate, :dev_routes) do
    # If you want to use the LiveDashboard in production, you should put
    # it behind authentication and allow only admins to access it.
    # If your application does not have an admins-only section yet,
    # you can use Plug.BasicAuth to set up some basic authentication
    # as long as you are also using SSL (which you should anyway).
    import Phoenix.LiveDashboard.Router

    scope "/dev" do
      pipe_through [:fetch_session, :protect_from_forgery]

      live_dashboard "/dashboard", metrics: AttenuateWeb.Telemetry
      forward "/mailbox", Plug.Swoosh.MailboxPreview
    end
  end
end
