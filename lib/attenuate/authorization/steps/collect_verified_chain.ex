defmodule Attenuate.Authorization.Steps.CollectVerifiedChain do
  @moduledoc """
  Puts together, from the root to the leaf, what the decision records of an
  authentic chain: the `jti` of the root and the delegated links as the
  verification returned them. Denied chains count too, so this step has no
  `denial_reason` guard.
  """

  alias Attenuate.Authorization.{ChainAuthenticated, Request}
  alias Attenuate.Storable

  @spec call(Request.t()) :: Request.t()
  def call(%Request{verified_delegation_links: [_ | _]} = request),
    do: collect_delegated_chain(request)

  def call(%Request{chain_jtis: [_root_alone]} = request), do: collect_root_alone(request)
  def call(request), do: request

  # Delegation links only come from an authentic chain.
  defp collect_delegated_chain(request) do
    [first | _] = links = request.verified_delegation_links
    chain = [%{jti: first.parent_jti} | links]

    %{request | verified_chain: Storable.replace_nul_characters(chain)}
  end

  # A root alone has no delegation link to tell that it was authenticated.
  defp collect_root_alone(request) do
    case ChainAuthenticated.call(request) do
      true -> %{request | verified_chain: [%{jti: request.leaf_jti}]}
      false -> request
    end
  end
end
