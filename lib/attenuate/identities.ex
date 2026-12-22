defmodule Attenuate.Identities do
  @moduledoc "The identities known to the server."

  alias Attenuate.Identities.Identity
  alias Attenuate.Identities.Queries

  @doc """
  The DIDs accepted as the issuer of a root token: every identity of type
  `issuer`, except those whose own key (`<did>#<fragment>`) is revoked.
  """
  @spec trusted_root_issuer_dids() :: [String.t()]
  defdelegate trusted_root_issuer_dids, to: Queries.TrustedRootIssuerDids, as: :call

  @doc "The identity of `did` if it is accepted as the issuer of a root token."
  @spec trusted_root_issuer(String.t()) :: Identity.t() | nil
  defdelegate trusted_root_issuer(did), to: Queries.TrustedRootIssuer, as: :call

  @spec identity_by_did(String.t()) :: Identity.t() | nil
  defdelegate identity_by_did(did), to: Queries.IdentityByDid, as: :call
end
