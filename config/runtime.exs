import Config

# config/runtime.exs is executed for all environments, including
# during releases. It is executed after compilation and before the
# system starts, so it is typically used to load production configuration
# and secrets from environment variables or elsewhere. Do not define
# any compile-time configuration in here, as it won't be applied.
# The block below contains prod specific runtime configuration.

# ## Using releases
#
# If you use `mix release`, you need to explicitly enable the server
# by passing the PHX_SERVER=true when you start it:
#
#     PHX_SERVER=true bin/attenuate start
#
# Alternatively, you can use `mix phx.gen.release` to generate a `bin/server`
# script that automatically sets the env var above.
if System.get_env("PHX_SERVER") do
  config :attenuate, AttenuateWeb.Endpoint, server: true
end

config :attenuate, AttenuateWeb.Endpoint,
  http: [port: String.to_integer(System.get_env("PORT", "4000"))]

# In development and test, secrets come from the environment, completed by the
# .env file (see .env.example). Variables already set take precedence.
if config_env() in [:dev, :test] do
  env_file = Path.expand("../.env", __DIR__)

  if File.exists?(env_file) do
    env_file
    |> File.read!()
    |> String.split("\n")
    |> Enum.map(&String.trim/1)
    |> Enum.reject(&(&1 == "" or String.starts_with?(&1, "#")))
    |> Enum.map(&String.split(&1, "=", parts: 2))
    |> Enum.each(fn
      [variable, value] when value != "" ->
        System.get_env(variable) || System.put_env(variable, value)

      [variable | _] ->
        # The line is not printed in full: it may hold a secret.
        raise "no value for #{String.slice(variable, 0, 30)} in .env"
    end)
  end

  fetch_secret = fn variable ->
    System.get_env(variable) ||
      raise "environment variable #{variable} is missing. Copy .env.example to .env and fill it."
  end

  config :attenuate, Attenuate.Repo,
    username: fetch_secret.("POSTGRES_USER"),
    password: fetch_secret.("POSTGRES_PASSWORD")

  config :attenuate, AttenuateWeb.Endpoint, secret_key_base: fetch_secret.("SECRET_KEY_BASE")
end

# The private key that signs root tokens, as a 32 byte Ed25519 seed in hex. It
# never comes from the database or from a request.
issuer_signing_seed =
  case Base.decode16(System.get_env("ISSUER_SIGNING_SEED", ""), case: :mixed) do
    {:ok, <<seed::binary-size(32)>>} ->
      seed

    _ ->
      raise "ISSUER_SIGNING_SEED must be set to 64 hexadecimal digits. Generate one with: openssl rand -hex 32"
  end

config :attenuate, :issuer_signing_seed, issuer_signing_seed

# Protects issuing root tokens and revoking links.
admin_api_key =
  case System.get_env("ADMIN_API_KEY", "") do
    key when byte_size(key) >= 32 ->
      key

    _ ->
      raise "ADMIN_API_KEY must be set, with at least 32 characters. Generate one with: openssl rand -hex 32"
  end

config :attenuate, :admin_api_key, admin_api_key

# The HTTP Basic credentials of the dashboard. A user name cannot hold a ":".
dashboard_username = System.get_env("DASHBOARD_USERNAME", "")

if dashboard_username == "" or String.contains?(dashboard_username, ":") do
  raise "DASHBOARD_USERNAME must be set, without \":\""
end

dashboard_password =
  case System.get_env("DASHBOARD_PASSWORD", "") do
    password when byte_size(password) >= 32 ->
      password

    _ ->
      raise "DASHBOARD_PASSWORD must be set, with at least 32 characters. Generate one with: openssl rand -hex 32"
  end

config :attenuate,
  dashboard_username: dashboard_username,
  dashboard_password: dashboard_password

# The longest validity (expires_at - not_before) of a root token. 30 days.
root_token_max_ttl_seconds =
  String.to_integer(System.get_env("ROOT_TOKEN_MAX_TTL_SECONDS", "2592000"))

if root_token_max_ttl_seconds <= 0 do
  raise "ROOT_TOKEN_MAX_TTL_SECONDS must be a positive number of seconds"
end

config :attenuate, :root_token_max_ttl_seconds, root_token_max_ttl_seconds

if config_env() == :prod do
  database_url =
    System.get_env("DATABASE_URL") ||
      raise """
      environment variable DATABASE_URL is missing.
      For example: ecto://USER:PASS@HOST/DATABASE
      """

  maybe_ipv6 = if System.get_env("ECTO_IPV6") in ~w(true 1), do: [:inet6], else: []

  redis_url =
    System.get_env("REDIS_URL") ||
      raise """
      environment variable REDIS_URL is missing.
      For example: redis://HOST:6379/0
      """

  config :attenuate, :redis_url, redis_url

  config :attenuate, Attenuate.Repo,
    # ssl: true,
    url: database_url,
    pool_size: String.to_integer(System.get_env("POOL_SIZE") || "10"),
    # For machines with several cores, consider starting multiple pools of `pool_size`
    # pool_count: 4,
    socket_options: maybe_ipv6

  # The secret key base is used to sign/encrypt cookies and other secrets.
  # It is never checked into version control: every environment reads it from
  # an environment variable, and prod must use its own value.
  secret_key_base =
    System.get_env("SECRET_KEY_BASE") ||
      raise """
      environment variable SECRET_KEY_BASE is missing.
      You can generate one by calling: mix phx.gen.secret
      """

  host = System.get_env("PHX_HOST") || "example.com"

  config :attenuate, :dns_cluster_query, System.get_env("DNS_CLUSTER_QUERY")

  config :attenuate, AttenuateWeb.Endpoint,
    url: [host: host, port: 443, scheme: "https"],
    http: [
      # Enable IPv6 and bind on all interfaces.
      # Set it to  {0, 0, 0, 0, 0, 0, 0, 1} for local network only access.
      # See the documentation on https://bandit.hexdocs.pm/Bandit.html#t:options/0
      # for details about using IPv6 vs IPv4 and loopback vs public addresses.
      ip: {0, 0, 0, 0, 0, 0, 0, 0}
    ],
    secret_key_base: secret_key_base

  # ## SSL Support
  #
  # To get SSL working, you will need to add the `https` key
  # to your endpoint configuration:
  #
  #     config :attenuate, AttenuateWeb.Endpoint,
  #       https: [
  #         ...,
  #         port: 443,
  #         cipher_suite: :strong,
  #         keyfile: System.get_env("SOME_APP_SSL_KEY_PATH"),
  #         certfile: System.get_env("SOME_APP_SSL_CERT_PATH")
  #       ]
  #
  # The `cipher_suite` is set to `:strong` to support only the
  # latest and more secure SSL ciphers. This means old browsers
  # and clients may not be supported. You can set it to
  # `:compatible` for wider support.
  #
  # `:keyfile` and `:certfile` expect an absolute path to the key
  # and cert in disk or a relative path inside priv, for example
  # "priv/ssl/server.key". For all supported SSL configuration
  # options, see https://plug.hexdocs.pm/Plug.SSL.html#configure/1
  #
  # We also recommend setting `force_ssl` in your config/prod.exs,
  # ensuring no data is ever sent via http, always redirecting to https:
  #
  #     config :attenuate, AttenuateWeb.Endpoint,
  #       force_ssl: [hsts: true]
  #
  # Check `Plug.SSL` for all available options in `force_ssl`.

  # ## Configuring the mailer
  #
  # In production you need to configure the mailer to use a different adapter.
  # Here is an example configuration for Mailgun:
  #
  #     config :attenuate, Attenuate.Mailer,
  #       adapter: Swoosh.Adapters.Mailgun,
  #       api_key: System.get_env("MAILGUN_API_KEY"),
  #       domain: System.get_env("MAILGUN_DOMAIN")
  #
  # Most non-SMTP adapters require an API client. Swoosh supports Req, Hackney,
  # and Finch out-of-the-box. This configuration is typically done at
  # compile-time in your config/prod.exs:
  #
  #     config :swoosh, :api_client, Swoosh.ApiClient.Req
  #
  # See https://swoosh.hexdocs.pm/Swoosh.html#module-installation for details.
end
