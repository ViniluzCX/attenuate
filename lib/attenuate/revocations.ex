defmodule Attenuate.Revocations do
  @moduledoc """
  Revoked links. Postgres (`revoked_token_links`) is the source of truth and Redis
  (`revoked_link:<jti>`) is a cache of it.

  Only a hit in the cache is conclusive. A link missing from it is confirmed in
  Postgres, because the cache may have lost an entry or never received it.
  """

  import Ecto.Query

  alias Attenuate.{Identities, Repo, Storable}
  alias Attenuate.Revocations.{Revocation, RevokedTokenLink}
  alias Attenuate.Tokens.IssuedRootToken

  require Logger

  # A slow cache must not hold the request: Postgres answers instead.
  @redis_timeout 500

  @max_safe_integer 9_007_199_254_740_991
  # The width of the column.
  @max_reason_length 255

  @doc """
  Revokes a link from `params`, a map with string keys: `"jti"`,
  `"revoked_by_did"`, `"revocation_reason"` and `"expires_at"` (the `exp` of the
  link, in Unix seconds), which a root token issued here does not need.

  Revoking a revoked link again succeeds, with the first record and
  `already_revoked?`.

  The caller is not authenticated: `revoked_by_did` is declared, not proven.
  """
  @spec revoke(map()) :: Revocation.t()
  def revoke(params) do
    params
    |> build_revocation()
    |> load_revoker()
    |> load_expiry()
    |> store_revocation()
  end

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

  defp build_revocation(
         %{"jti" => jti, "revoked_by_did" => did, "revocation_reason" => reason} = params
       )
       when is_binary(jti) and is_binary(did) and is_binary(reason) do
    revocation = %Revocation{
      jti: jti,
      revoked_by_did: did,
      revocation_reason: reason,
      expires_at: params["expires_at"]
    }

    valid? =
      link_id?(jti) and Storable.storable?([did, reason]) and
        String.length(reason) in 1..@max_reason_length and expiry?(revocation.expires_at)

    case valid? do
      true -> revocation
      false -> halt(revocation, :invalid_request)
    end
  end

  defp build_revocation(_params), do: halt(%Revocation{}, :invalid_request)

  # 16 bytes in base64url, canonical (section 4 of the spec).
  defp link_id?(jti) do
    case Base.url_decode64(jti, padding: false) do
      {:ok, <<bytes::binary-size(16)>>} -> Base.url_encode64(bytes, padding: false) == jti
      _ -> false
    end
  end

  defp expiry?(nil), do: true
  defp expiry?(expires_at), do: is_integer(expires_at) and expires_at in 1..@max_safe_integer

  defp load_revoker(%Revocation{halted?: true} = revocation), do: revocation

  defp load_revoker(revocation) do
    case Identities.identity_by_did(revocation.revoked_by_did) do
      nil -> halt(revocation, :unknown_revoker)
      identity -> %{revocation | revoked_by_identity_id: identity.id}
    end
  rescue
    error in [DBConnection.ConnectionError, Postgrex.Error] ->
      store_unavailable(revocation, error)
  end

  # The expiry of a root issued here is known and prevails over the given one.
  defp load_expiry(%Revocation{halted?: true} = revocation), do: revocation

  defp load_expiry(revocation) do
    case Repo.get(IssuedRootToken, revocation.jti) do
      %IssuedRootToken{exp: exp} -> %{revocation | expires_at: exp}
      nil when is_nil(revocation.expires_at) -> halt(revocation, :invalid_request)
      nil -> revocation
    end
  rescue
    error in [DBConnection.ConnectionError, Postgrex.Error] ->
      store_unavailable(revocation, error)
  end

  defp store_revocation(%Revocation{halted?: true} = revocation), do: revocation

  defp store_revocation(revocation) do
    revocation.jti
    |> revoke_link(
      revocation.revoked_by_identity_id,
      revocation.revocation_reason,
      revocation.expires_at
    )
    |> case do
      {:ok, link} -> %{revocation | revoked_link: link}
      {:error, changeset} -> revoked_before(revocation, changeset)
    end
  rescue
    error in [DBConnection.ConnectionError, Postgrex.Error] ->
      store_unavailable(revocation, error)
  end

  # A repeat also writes the cache again, in case the first write failed.
  defp revoked_before(revocation, %{errors: [jti: _]}) do
    {:ok, link} =
      cache({:ok, Repo.get!(RevokedTokenLink, revocation.jti)}, revocation.expires_at)

    %{revocation | revoked_link: link, already_revoked?: true}
  end

  # The revoker was removed between the two steps.
  defp revoked_before(revocation, _changeset), do: halt(revocation, :unknown_revoker)

  defp store_unavailable(revocation, error) do
    Logger.error("revocation not recorded: #{Exception.message(error)}")
    halt(revocation, :store_unavailable)
  end

  defp halt(revocation, revocation_error),
    do: %{revocation | revocation_error: revocation_error, halted?: true}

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
