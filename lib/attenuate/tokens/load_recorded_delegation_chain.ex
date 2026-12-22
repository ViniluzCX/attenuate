defmodule Attenuate.Tokens.LoadRecordedDelegationChain do
  @moduledoc """
  The chain a decision recorded. The delegated links are shown as recorded; only
  the root is looked up, among the tokens issued here.
  """

  alias Attenuate.Tokens.{DelegationChain, DelegationNode, FindRootDelegationNode}
  alias Attenuate.Tokens.{MarkRevokedDelegations, NameDelegationParticipants}

  @spec call([map()]) :: DelegationChain.t()
  def call(recorded_chain) do
    recorded_chain
    |> put_root_above_delegated_links()
    |> mark_revoked_links()
    |> name_participants()
  end

  defp put_root_above_delegated_links([%{"jti" => root_jti} | links]) do
    delegated = Enum.map(links, &DelegationNode.from_recorded_link/1)

    root_jti
    |> FindRootDelegationNode.call()
    |> build_chain(delegated)
  end

  # A root signed outside the server is not among the issued tokens, and a `jti`
  # that could not have delegated the first link belongs to another one.
  defp build_chain(nil, delegated), do: chain_without_root(delegated)

  defp build_chain(root, [first | _] = delegated) do
    case DelegationNode.delegated_by?(first, root) do
      true -> chain_with_root(root, delegated)
      false -> chain_without_root(delegated)
    end
  end

  defp build_chain(root, []), do: chain_with_root(root, [])

  defp chain_with_root(root, delegated) do
    %DelegationChain{
      nodes: [root | delegated],
      source: :recorded,
      complete?: true,
      first_position: 0
    }
  end

  defp chain_without_root(delegated),
    do: %DelegationChain{nodes: delegated, source: :recorded, first_position: 1}

  defp mark_revoked_links(chain),
    do: %{chain | nodes: MarkRevokedDelegations.call(chain.nodes)}

  defp name_participants(chain),
    do: %{chain | nodes: NameDelegationParticipants.call(chain.nodes)}
end
