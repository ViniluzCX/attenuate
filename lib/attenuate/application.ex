defmodule Attenuate.Application do
  # See https://elixir.hexdocs.pm/Application.html
  # for more information on OTP Applications
  @moduledoc false

  use Application

  @impl true
  def start(_type, _args) do
    children = [
      AttenuateWeb.Telemetry,
      Attenuate.Repo,
      # Connects in the background: the application starts even with Redis down.
      {Redix, {Application.fetch_env!(:attenuate, :redis_url), [name: Attenuate.Redis]}},
      {DNSCluster, query: Application.get_env(:attenuate, :dns_cluster_query) || :ignore},
      {Phoenix.PubSub, name: Attenuate.PubSub},
      # Start a worker by calling: Attenuate.Worker.start_link(arg)
      # {Attenuate.Worker, arg},
      # Start to serve requests, typically the last entry
      AttenuateWeb.Endpoint
    ]

    # See https://elixir.hexdocs.pm/Supervisor.html
    # for other strategies and supported options
    opts = [strategy: :one_for_one, name: Attenuate.Supervisor]
    Supervisor.start_link(children, opts)
  end

  # Tell Phoenix to update the endpoint configuration
  # whenever the application is updated.
  @impl true
  def config_change(changed, _new, removed) do
    AttenuateWeb.Endpoint.config_change(changed, removed)
    :ok
  end
end
