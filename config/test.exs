import Config

# Configure your database
#
# The MIX_TEST_PARTITION environment variable can be used
# to provide built-in test partitioning in CI environment.
# Run `mix help test` for more information.
config :attenuate, Attenuate.Repo,
  hostname: "localhost",
  database: "attenuate_test#{System.get_env("MIX_TEST_PARTITION")}",
  pool: Ecto.Adapters.SQL.Sandbox,
  pool_size: System.schedulers_online() * 2

# A logical database of its own, apart from the development one.
config :attenuate, :redis_url, "redis://localhost:6379/1"

# How long the decision list waits between two live reloads.
config :attenuate, :dashboard_refresh_cooldown_ms, 50

# We don't run a server during test. If one is required,
# you can enable the server option below.
config :attenuate, AttenuateWeb.Endpoint,
  http: [ip: {127, 0, 0, 1}, port: 4002],
  server: false

# In test we don't send emails
config :attenuate, Attenuate.Mailer, adapter: Swoosh.Adapters.Test

# Disable swoosh api client as it is only required for production adapters
config :swoosh, :api_client, false

# Print only warnings and errors during test
config :logger, level: :warning

# Initialize plugs at runtime for faster test compilation
config :phoenix, :plug_init_mode, :runtime

# Sort query params output of verified routes for robust url comparisons
config :phoenix,
  sort_verified_routes_query_params: true
