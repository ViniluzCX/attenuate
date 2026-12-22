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
  def call(%{expires_at: expires_at} = revocation) do
    %RevokedTokenLink{
      jti: revocation.jti,
      revoked_by_identity_id: revocation.revoked_by_identity_id,
      revocation_reason: revocation.revocation_reason
    }
    |> Ecto.Changeset.change()
    |> Ecto.Changeset.unique_constraint(:jti, name: :revoked_token_links_pkey)
    |> Ecto.Changeset.foreign_key_constraint(:revoked_by_identity_id)
    |> Repo.insert()
    |> cache(expires_at)
  end

  defp cache({:ok, link}, expires_at) do
    :ok = Cache.put(link.jti, expires_at)
    {:ok, link}
  end

  defp cache(error, _expires_at), do: error
end
