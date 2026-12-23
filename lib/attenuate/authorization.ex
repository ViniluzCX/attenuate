defmodule Attenuate.Authorization do
  @moduledoc """
  Decides whether a chain of capability tokens authorizes a request, and records
  the decision.

  Besides the `denial_reason`s of `spec/token-format.md`, a request can be denied
  for reasons outside the token:

    * `:invalid_request`: the params are not a request. Not recorded.
    * `:revocation_store_unavailable`: neither Redis nor Postgres can tell which
      links are revoked.
    * `:trusted_issuers_unavailable`: the trusted issuers cannot be read.
    * `:audit_unavailable`: the request was accepted, but the decision could not
      be recorded.
    * `:verification_failed`: the NIF returned an error.

  Every one of them denies.
  """

  alias Attenuate.Authorization.{AuthorizationDecision, AuthorizeRequest, Request}
  alias Attenuate.Authorization.{ChainAuthenticated, LoadDecisionChain}
  alias Attenuate.Authorization.{DecisionBroadcast, DecisionPage, ListAuthorizationDecisions}
  alias Attenuate.Authorization.Queries.AuthorizationDecisionById
  alias Attenuate.Tokens.DelegationChain

  @doc """
  Runs the pipeline over `params`, a map with string keys: `"token"`,
  `"requested_resource"`, `"requested_action"` and `"request_context"`.
  """
  @spec authorize_request(map()) :: Request.t()
  defdelegate authorize_request(params), to: AuthorizeRequest, as: :call

  @doc "A page of the recorded decisions. See `ListAuthorizationDecisions`."
  @spec list_decisions(map()) :: DecisionPage.t()
  defdelegate list_decisions(params), to: ListAuthorizationDecisions, as: :call

  @doc "One recorded decision."
  @spec decision(String.t()) :: AuthorizationDecision.t() | nil
  defdelegate decision(id), to: AuthorizationDecisionById, as: :call

  @doc "Whether the chain of a decision passed authentication."
  @spec chain_authenticated?(AuthorizationDecision.t()) :: boolean()
  defdelegate chain_authenticated?(decision), to: ChainAuthenticated, as: :call

  @doc "The delegation chain of a decision, or `nil` when it cannot be shown."
  @spec decision_chain(AuthorizationDecision.t() | nil) :: DelegationChain.t() | nil
  defdelegate decision_chain(decision), to: LoadDecisionChain, as: :call

  @doc "Sends the caller a message for each decision recorded from now on."
  @spec subscribe_to_decisions() :: :ok | {:error, term()}
  defdelegate subscribe_to_decisions(), to: DecisionBroadcast, as: :subscribe
end
