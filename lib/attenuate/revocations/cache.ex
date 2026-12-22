defmodule Attenuate.Revocations.Cache do
  @moduledoc "The Redis cache of revoked links: `revoked_link:<jti>`."

  require Logger

  # A slow cache must not hold the request: Postgres answers instead.
  @redis_timeout 500

  @doc "The Redis key of a revoked link."
  def key(jti), do: "revoked_link:" <> jti

  @doc """
  Caches the revocation of `jti` until `expires_at` (Unix seconds). A failure is
  only logged: Postgres holds the revocation.
  """
  @spec put(String.t(), integer()) :: :ok
  def put(jti, expires_at) do
    case command(["SET", key(jti), "1", "EXAT", expires_at]) do
      {:ok, _} -> :ok
      {:error, error} -> Logger.warning("revocation not cached: #{Exception.message(error)}")
    end
  end

  @doc "The cached value of each of `jtis`, in order: `nil` for a miss."
  @spec get_many([String.t()]) :: {:ok, [String.t() | nil]} | {:error, Exception.t()}
  def get_many(jtis), do: command(["MGET" | Enum.map(jtis, &key/1)])

  defp command(command), do: Redix.command(connection(), command, timeout: @redis_timeout)

  # Configurable so that tests can point to a Redis that is down.
  defp connection, do: Application.get_env(:attenuate, :redis_connection, Attenuate.Redis)
end
