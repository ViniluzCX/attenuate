defmodule Attenuate.Tokens.DelegationNode do
  @moduledoc """
  One link of a delegation chain or tree. The root has no `parent_jti`, and only
  it has `not_before`: the observed links do not keep theirs. Times are Unix
  seconds.
  """

  alias Attenuate.Identities.Identity
  alias Attenuate.Tokens.{IssuedRootToken, ObservedDelegationLink}

  @type revocation :: :not_revoked | :revoked | :revoked_by_ancestor | :unknown

  @type t :: %__MODULE__{}

  defstruct [
    :jti,
    :parent_jti,
    :issuer_did,
    :issuer_name,
    :audience_did,
    :audience_name,
    :capabilities,
    :not_before,
    :expires_at,
    revocation: :not_revoked
  ]

  @spec from_root_token(IssuedRootToken.t(), Identity.t(), Identity.t()) :: t()
  def from_root_token(token, issuer, audience) do
    %__MODULE__{
      jti: token.jti,
      issuer_did: issuer.did,
      audience_did: audience.did,
      capabilities: token.capabilities,
      not_before: token.nbf,
      expires_at: token.exp
    }
  end

  @spec from_observed_link(ObservedDelegationLink.t()) :: t()
  def from_observed_link(link) do
    %__MODULE__{
      jti: link.jti,
      parent_jti: link.parent_jti,
      issuer_did: link.issuer_did,
      audience_did: link.audience_did,
      capabilities: link.capabilities,
      expires_at: link.exp
    }
  end

  @doc "A delegated link as a decision recorded it, with string keys."
  @spec from_recorded_link(map()) :: t()
  def from_recorded_link(link) do
    %__MODULE__{
      jti: link["jti"],
      parent_jti: link["parent_jti"],
      issuer_did: link["issuer_did"],
      audience_did: link["audience_did"],
      capabilities: link["capabilities"],
      expires_at: link["exp"]
    }
  end

  @doc """
  Whether `child` can hang from `parent`: only the audience of a link can
  delegate it. A `jti` is chosen by the signer, so another chain may repeat one.
  """
  @spec delegated_by?(t(), t()) :: boolean()
  def delegated_by?(child, parent), do: child.issuer_did == parent.audience_did
end
