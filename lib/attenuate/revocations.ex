defmodule Attenuate.Revocations do
  @moduledoc """
  Revoked links. Postgres (`revoked_token_links`) is the source of truth and Redis
  (`revoked_link:<jti>`) is a cache of it.

  Only a hit in the cache is conclusive. A link missing from it is confirmed in
  Postgres, because the cache may have lost an entry or never received it.
  """

  import Ecto.Query

  alias Attenuate.Repo
  alias Attenuate.Revocations.RevokedTokenLink

  require Logger

  # A slow cache must not hold the request: Postgres answers instead.
  @redis_timeout 500

  @doc "The Redis key of a revoked link."
  def cache_key(jti), do: "revoked_link:" <> jti

  @doc """
  Records the revocation in Postgres and caches it until `expires_at` (Unix
  seconds), the `exp` of the link. A failure of the cache does not undo it.
  """
  @spec revoke_link(String.t(), Ecto.UUID.t(), String.t(), integer()) ::
          {:ok, RevokedTokenLink.t()} | {:error, Ecto.Changeset.t()}
  def revoke_link(jti, revoked_by_identity_id, revocation_reason, expires_at) do
    %RevokedTokenLink{
      jti: jti,
      revoked_by_identity_id: revoked_by_identity_id,
      revocation_reason: revocation_reason
    }
    |> Ecto.Changeset.change()
    |> Ecto.Changeset.unique_constraint(:jti, name: :revoked_token_links_pkey)
    |> Ecto.Changeset.foreign_key_constraint(:revoked_by_identity_id)
    |> Repo.insert()
    |> cache(expires_at)
  end

  defp cache({:ok, link}, expires_at) do
    case redis(["SET", cache_key(link.jti), "1", "EXAT", expires_at]) do
      {:ok, _} -> :ok
      {:error, error} -> Logger.warning("revocation not cached: #{Exception.message(error)}")
    end

    {:ok, link}
  end

  defp cache(error, _expires_at), do: error

  @doc """
  Which of `jtis` are revoked. `:unavailable` when neither Redis nor Postgres can
  answer.
  """
  @spec revoked_among([String.t()]) :: {:ok, [String.t()]} | :unavailable
  def revoked_among([]), do: {:ok, []}

  def revoked_among(jtis) do
    case redis(["MGET" | Enum.map(jtis, &cache_key/1)]) do
      {:ok, values} -> confirm_misses(jtis, values)
      {:error, error} -> fall_back(jtis, error)
    end
  end

  defp confirm_misses(jtis, values) do
    {hits, misses} =
      jtis |> Enum.zip(values) |> Enum.split_with(fn {_jti, value} -> value != nil end)

    cached = Enum.map(hits, &elem(&1, 0))

    case stored_among(Enum.map(misses, &elem(&1, 0))) do
      {:ok, stored} -> {:ok, cached ++ stored}
      # Postgres is out and the cache answered: its answer stands.
      :unavailable -> {:ok, cached}
    end
  end

  defp fall_back(jtis, error) do
    Logger.warning("revocation cache unavailable: #{Exception.message(error)}")
    stored_among(jtis)
  end

  defp stored_among([]), do: {:ok, []}

  defp stored_among(jtis) do
    {:ok, Repo.all(from link in RevokedTokenLink, where: link.jti in ^jtis, select: link.jti)}
  rescue
    error in [DBConnection.ConnectionError, Postgrex.Error] ->
      Logger.error("revocation store unavailable: #{Exception.message(error)}")
      :unavailable
  end

  defp redis(command) do
    Redix.command(connection(), command, timeout: @redis_timeout)
  end

  # Configurable so that tests can point to a Redis that is down.
  defp connection, do: Application.get_env(:attenuate, :redis_connection, Attenuate.Redis)
end
