# This file is responsible for configuring your application
# and its dependencies with the aid of the Config module.
#
# This configuration file is loaded before any dependency and
# is restricted to this project.

# General application configuration
import Config

config :attenuate,
  ecto_repos: [Attenuate.Repo],
  generators: [timestamp_type: :utc_datetime]

# Configure the endpoint
config :attenuate, AttenuateWeb.Endpoint,
  url: [host: "localhost"],
  adapter: Bandit.PhoenixAdapter,
  render_errors: [
    formats: [json: AttenuateWeb.ErrorJSON],
    layout: false
  ],
  pubsub_server: Attenuate.PubSub,
  live_view: [signing_salt: "+k99hJ0Z"]

# Languages of the web interface.
config :attenuate, AttenuateWeb.Gettext, locales: ~w(en pt_BR), default_locale: "en"

# Configure the mailer
#
# By default it uses the "Local" adapter which stores the emails
# locally. You can see the emails in your browser, at "/dev/mailbox".
#
# For production it's recommended to configure a different adapter
# at the `config/runtime.exs`.
config :attenuate, Attenuate.Mailer, adapter: Swoosh.Adapters.Local

# Configure Elixir's Logger
config :logger, :default_formatter,
  format: "$time $metadata[$level] $message\n",
  metadata: [:request_id]

# Params whose key contains one of these are logged as "[FILTERED]". Setting the
# list replaces Phoenix's default, hence "password".
config :phoenix, :filter_parameters, ["password", "token"]

# Use Jason for JSON parsing in Phoenix
config :phoenix, :json_library, Jason

# Import environment specific config. This must remain at the bottom
# of this file so it overrides the configuration defined above.
import_config "#{config_env()}.exs"
