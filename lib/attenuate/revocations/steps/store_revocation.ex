defmodule Attenuate.Revocations.Steps.StoreRevocation do
  @moduledoc "Records the revocation. A repeated one keeps the first record."

  alias Attenuate.Revocations.{Cache, Revocation, RevokeLink}
  alias Attenuate.Revocations.Queries.RevokedTokenLinkByJti

  @spec call(Revocation.t()) :: Revocation.t()
  def call(%Revocation{revocation_error: nil} = revocation) do
    revocation
    |> Map.take([:jti, :revoked_by_identity_id, :revocation_reason, :expires_at])
    |> RevokeLink.call()
    |> case do
      {:ok, link} -> %{revocation | revoked_link: link}
      {:error, changeset} -> revoked_before(revocation, changeset)
    end
  rescue
    error in [DBConnection.ConnectionError, Postgrex.Error] ->
      Revocation.store_unavailable(revocation, error)
  end

  def call(revocation), do: revocation

  # A repeat also writes the cache again, in case the first write failed.
  defp revoked_before(revocation, %{errors: [jti: _]}) do
    link = RevokedTokenLinkByJti.call(revocation.jti)
    :ok = Cache.put(link.jti, revocation.expires_at)

    %{revocation | revoked_link: link, already_revoked?: true}
  end

  # The revoker was removed between the two steps.
  defp revoked_before(revocation, _changeset),
    do: Revocation.refuse(revocation, :unknown_revoker)
end
