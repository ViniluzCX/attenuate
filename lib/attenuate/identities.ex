defmodule Attenuate.Identities do
  @moduledoc "The identities known to the server."

  import Ecto.Query

  alias Attenuate.Identities.{Identity, IdentitySigningKey}
  alias Attenuate.Repo

  @doc """
  The DIDs accepted as the issuer of a root token: every identity of type
  `issuer`, except those whose own key (`<did>#<fragment>`) is revoked.
  """
  @spec trusted_root_issuer_dids() :: [String.t()]
  def trusted_root_issuer_dids do
    revoked_own_key =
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

    Repo.all(
      from identity in Identity,
        as: :identity,
        where: identity.identity_type == :issuer,
        where: not exists(revoked_own_key),
        select: identity.did
    )
  end
end
