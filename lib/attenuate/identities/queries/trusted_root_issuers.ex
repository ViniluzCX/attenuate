defmodule Attenuate.Identities.Queries.TrustedRootIssuers do
  @moduledoc """
  The identities accepted as the issuer of a root token, as a query to be
  composed: it runs nothing.
  """

  import Ecto.Query

  alias Attenuate.Identities.{Identity, IdentitySigningKey}

  @spec call() :: Ecto.Query.t()
  def call do
    issuer_identities()
    |> excluding_revoked_own_key()
  end

  defp issuer_identities do
    from identity in Identity,
      as: :identity,
      where: identity.identity_type == :issuer
  end

  defp excluding_revoked_own_key(issuers) do
    revoked_own_key = revoked_own_key()

    where(issuers, not exists(revoked_own_key))
  end

  defp revoked_own_key do
    from key in IdentitySigningKey,
      where: key.identity_id == parent_as(:identity).id,
      where: key.key_status == :revoked,
      # "did:key:" has 8 characters; the fragment is what follows.
      where:
        key.kid ==
          fragment(
            "? || '#' || substr(?, 9)",
            parent_as(:identity).did,
            parent_as(:identity).did
          )
  end
end
