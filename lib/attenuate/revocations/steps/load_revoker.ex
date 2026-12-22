defmodule Attenuate.Revocations.Steps.LoadRevoker do
  @moduledoc "Loads the identity that revokes."

  alias Attenuate.Identities
  alias Attenuate.Revocations.Revocation

  @spec call(Revocation.t()) :: Revocation.t()
  def call(%Revocation{revocation_error: nil} = revocation) do
    case Identities.identity_by_did(revocation.revoked_by_did) do
      nil -> Revocation.refuse(revocation, :unknown_revoker)
      identity -> %{revocation | revoked_by_identity_id: identity.id}
    end
  rescue
    error in [DBConnection.ConnectionError, Postgrex.Error] ->
      Revocation.store_unavailable(revocation, error)
  end

  def call(revocation), do: revocation
end
