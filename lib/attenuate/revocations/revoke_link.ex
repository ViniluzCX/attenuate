defmodule Attenuate.Revocations.RevokeLink do
  @moduledoc "Records a revocation in Postgres and then caches it."

  alias Attenuate.Repo
  alias Attenuate.Revocations.{Cache, RevokedTokenLink}

  @spec call(%{
          jti: String.t(),
          revoked_by_identity_id: Ecto.UUID.t(),
          revocation_reason: String.t(),
          expires_at: integer()
        }) :: {:ok, RevokedTokenLink.t()} | {:error, Ecto.Changeset.t()}
  def call(revocation) do
    revocation
    |> insert_revoked_token_link()
    |> cache_recorded_revocation(revocation)
  end

  defp insert_revoked_token_link(revocation) do
    %RevokedTokenLink{
      jti: revocation.jti,
      revoked_by_identity_id: revocation.revoked_by_identity_id,
      revocation_reason: revocation.revocation_reason
    }
    |> Ecto.Changeset.change()
    |> Ecto.Changeset.unique_constraint(:jti, name: :revoked_token_links_pkey)
    |> Ecto.Changeset.foreign_key_constraint(:revoked_by_identity_id)
    |> Repo.insert()
  end

  defp cache_recorded_revocation({:ok, link}, revocation) do
    :ok = Cache.put(link.jti, revocation.expires_at)
    {:ok, link}
  end

  defp cache_recorded_revocation(error, _revocation), do: error
end
