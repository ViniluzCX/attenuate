defmodule Attenuate.Authorization.LoadDecisionChain do
  @moduledoc """
  The delegation chain to show for a recorded decision, or `nil` when it cannot
  be shown: the `jti` of a token that was not authenticated says nothing about
  which links it holds.
  """

  alias Attenuate.Authorization.{AuthorizationDecision, ChainAuthenticated}
  alias Attenuate.Tokens
  alias Attenuate.Tokens.DelegationChain

  @spec call(AuthorizationDecision.t() | nil) :: DelegationChain.t() | nil
  def call(nil), do: nil
  def call(%{verified_chain: [_ | _]} = decision), do: load_recorded_chain(decision)

  # Decisions recorded before the chain was kept.
  def call(%{leaf_jti: nil}), do: nil
  def call(decision), do: load_authenticated_chain(decision)

  defp load_recorded_chain(decision),
    do: Tokens.recorded_delegation_chain(decision.verified_chain)

  defp load_authenticated_chain(decision) do
    case ChainAuthenticated.call(decision) do
      true -> Tokens.delegation_chain(decision.leaf_jti)
      false -> nil
    end
  end
end
