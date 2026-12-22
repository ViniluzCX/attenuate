defmodule Attenuate.Tokens.LoadDelegationChain do
  @moduledoc """
  The chain that ends at a `jti`, walking up through the recorded links until a
  root token. It stops at a `jti` already visited, at the depth of the spec and
  at a parent that could not have delegated its child.
  """

  alias Attenuate.Tokens.{DelegationChain, DelegationNode, FindRootDelegationNode}
  alias Attenuate.Tokens.{MarkRevokedDelegations, NameDelegationParticipants}
  alias Attenuate.Tokens.Queries.ObservedDelegationLinkByJti

  # Section 8 of the spec: links in a chain, counting the root.
  @max_chain_depth 5

  @spec call(String.t()) :: DelegationChain.t()
  def call(leaf_jti) do
    leaf_jti
    |> walk_up_to_root()
    |> mark_revoked_links()
    |> name_participants()
  end

  defp walk_up_to_root(leaf_jti), do: walk_up(leaf_jti, [], MapSet.new())

  # `nodes` are the ones below `jti`, from the top down.
  defp walk_up(jti, nodes, visited) do
    cond do
      MapSet.member?(visited, jti) or length(nodes) == @max_chain_depth ->
        %DelegationChain{nodes: nodes}

      root = FindRootDelegationNode.call(jti) ->
        prepend_root(root, nodes)

      true ->
        climb(ObservedDelegationLinkByJti.call(jti), nodes, visited)
    end
  end

  defp prepend_root(root, nodes) do
    case accepts_as_parent?(root, nodes) do
      true -> %DelegationChain{nodes: [root | nodes], complete?: true, first_position: 0}
      false -> %DelegationChain{nodes: nodes}
    end
  end

  defp climb(nil, nodes, _visited), do: %DelegationChain{nodes: nodes}

  defp climb(link, nodes, visited) do
    node = DelegationNode.from_observed_link(link)

    case accepts_as_parent?(node, nodes) do
      true -> walk_up(node.parent_jti, [node | nodes], MapSet.put(visited, node.jti))
      false -> %DelegationChain{nodes: nodes}
    end
  end

  defp accepts_as_parent?(_parent, []), do: true
  defp accepts_as_parent?(parent, [child | _]), do: DelegationNode.delegated_by?(child, parent)

  defp mark_revoked_links(chain),
    do: %{chain | nodes: MarkRevokedDelegations.call(chain.nodes)}

  defp name_participants(chain),
    do: %{chain | nodes: NameDelegationParticipants.call(chain.nodes)}
end
