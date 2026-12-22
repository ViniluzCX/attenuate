defmodule Attenuate.Revocations do
  @moduledoc """
  Revoked links. Postgres (`revoked_token_links`) is the source of truth and Redis
  (`revoked_link:<jti>`) is a cache of it.

  Only a hit in the cache is conclusive. A link missing from it is confirmed in
  Postgres, because the cache may have lost an entry or never received it.
  """

  alias Attenuate.Revocations.{Cache, Revocation, RevokedTokenLink}
  alias Attenuate.Revocations.{Revoke, RevokedAmong, RevokeLink}

  @doc """
  Revokes a link from `params`, a map with string keys: `"jti"`,
  `"revoked_by_did"`, `"revocation_reason"` and `"expires_at"` (the `exp` of the
  link, in Unix seconds), which a root token issued here does not need.

  Revoking a revoked link again succeeds, with the first record and
  `already_revoked?`.

  Over HTTP the caller is authenticated as an admin, not as the identity in
  `revoked_by_did`, which is declared, not proven.
  """
  @spec revoke(map()) :: Revocation.t()
  defdelegate revoke(params), to: Revoke, as: :call

  @doc "The Redis key of a revoked link."
  defdelegate cache_key(jti), to: Cache, as: :key

  @doc """
  Records the revocation in Postgres and caches it until `expires_at` (Unix
  seconds), the `exp` of the link. A failure of the cache does not undo it.
  """
  @spec revoke_link(String.t(), Ecto.UUID.t(), String.t(), integer()) ::
          {:ok, RevokedTokenLink.t()} | {:error, Ecto.Changeset.t()}
  def revoke_link(jti, revoked_by_identity_id, revocation_reason, expires_at),
    do:
      RevokeLink.call(%{
        jti: jti,
        revoked_by_identity_id: revoked_by_identity_id,
        revocation_reason: revocation_reason,
        expires_at: expires_at
      })

  @doc """
  Which of `jtis` are revoked. `:unavailable` when neither Redis nor Postgres can
  answer.
  """
  @spec revoked_among([String.t()]) :: {:ok, [String.t()]} | :unavailable
  defdelegate revoked_among(jtis), to: RevokedAmong, as: :call
end
