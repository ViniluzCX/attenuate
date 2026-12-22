defmodule Attenuate.Tokens do
  @moduledoc """
  Issues root tokens, signed with the key of the server's issuer, and keeps the
  delegated links seen in use.

  An issuance fails with one of these `issuance_error`s:

    * `:invalid_request`: the params are not an issuance, or the validity is in
      the past, empty or longer than the maximum.
    * `:issuer_unavailable`: the identity of the key is not a registered issuer,
      or its key is revoked.
    * `:unknown_audience`: the audience is not a registered identity.
    * a `denial_reason` of the spec: the verifier would reject the token.
    * `:store_unavailable`: Postgres failed. No token is handed out unrecorded.
    * `:signing_failed`: the NIF returned an error.
  """

  alias Attenuate.Tokens.{Issuance, IssuedRootToken, IssueRootToken}
  alias Attenuate.Tokens.RecordObservedDelegationLinks
  alias Attenuate.Tokens.{DelegationChain, DelegationTree}
  alias Attenuate.Tokens.{LoadDelegationChain, LoadDelegationTree}
  alias Attenuate.Tokens.LoadRecordedDelegationChain
  alias Attenuate.Tokens.Queries.IssuedRootTokenByJti

  @doc """
  Runs the pipeline over `params`, a map with string keys: `"audience_did"`,
  `"capabilities"`, `"expires_at"` and, optionally, `"not_before"` (default: now).
  """
  @spec issue_root_token(map()) :: Issuance.t()
  defdelegate issue_root_token(params), to: IssueRootToken, as: :call

  @doc """
  Records delegated links whose signatures were verified, and returns how many
  were new. Raises when Postgres fails.
  """
  @spec record_observed_delegation_links([Attenuate.Native.delegation_link()]) ::
          non_neg_integer()
  defdelegate record_observed_delegation_links(delegation_links),
    to: RecordObservedDelegationLinks,
    as: :call

  @doc """
  The recorded chain that ends at `leaf_jti`. The `jti` must come from a chain
  whose signatures were verified.
  """
  @spec delegation_chain(String.t()) :: DelegationChain.t()
  defdelegate delegation_chain(leaf_jti), to: LoadDelegationChain, as: :call

  @doc "The chain a decision recorded, from its `verified_chain`."
  @spec recorded_delegation_chain([map()]) :: DelegationChain.t()
  defdelegate recorded_delegation_chain(verified_chain),
    to: LoadRecordedDelegationChain,
    as: :call

  @doc "The tree below a root token issued here, or `nil`."
  @spec delegation_tree(String.t()) :: DelegationTree.t() | nil
  defdelegate delegation_tree(root_jti), to: LoadDelegationTree, as: :call

  @doc "The record of a root token issued here."
  @spec issued_root_token(String.t()) :: IssuedRootToken.t() | nil
  defdelegate issued_root_token(jti), to: IssuedRootTokenByJti, as: :call
end
