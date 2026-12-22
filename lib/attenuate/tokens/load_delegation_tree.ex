defmodule Attenuate.Tokens.LoadDelegationTree do
  @moduledoc """
  The tree below a root token, one level at a time. A `jti` enters it once, a
  link only below the audience that could delegate it, and it stops at the depth
  of the spec and at `@max_nodes`.
  """

  alias Attenuate.Tokens.{DelegationNode, DelegationTree, FindRootDelegationNode}
  alias Attenuate.Tokens.{MarkRevokedDelegations, NameDelegationParticipants}
  alias Attenuate.Tokens.Queries.ObservedDelegationLinksByParentJtis

  # Section 8 of the spec: links in a chain, counting the root.
  @max_chain_depth 5
  # A holder can delegate any number of times.
  @max_nodes 500

  @spec call(String.t()) :: DelegationTree.t() | nil
  def call(root_jti) do
    root_jti
    |> find_root_node()
    |> walk_down_from_root()
    |> mark_revoked_links()
    |> name_participants()
  end

  defp find_root_node(root_jti), do: FindRootDelegationNode.call(root_jti)

  defp walk_down_from_root(nil), do: nil

  defp walk_down_from_root(root),
    do: walk_down([root], [root], MapSet.new([root.jti]), @max_chain_depth - 1)

  # `level` is the last one added to `nodes`.
  defp walk_down(level, nodes, _visited, levels_left) when level == [] or levels_left == 0,
    do: %DelegationTree{nodes: nodes}

  defp walk_down(level, nodes, visited, levels_left) do
    room = @max_nodes - length(nodes)
    links = links_below(level, room + 1)
    children = links |> children_of(level, visited) |> Enum.take(room)
    nodes = nodes ++ children

    case length(links) > room do
      true -> %DelegationTree{nodes: nodes, truncated?: true}
      false -> walk_down(children, nodes, visit(visited, children), levels_left - 1)
    end
  end

  defp links_below(level, limit) do
    ObservedDelegationLinksByParentJtis.call(%{
      parent_jtis: Enum.map(level, & &1.jti),
      limit: limit
    })
  end

  defp children_of(links, level, visited) do
    parents = Map.new(level, &{&1.jti, &1})

    links
    |> Enum.map(&DelegationNode.from_observed_link/1)
    |> Enum.filter(fn child ->
      not MapSet.member?(visited, child.jti) and
        DelegationNode.delegated_by?(child, Map.fetch!(parents, child.parent_jti))
    end)
  end

  defp visit(visited, nodes), do: Enum.into(nodes, visited, & &1.jti)

  defp mark_revoked_links(nil), do: nil

  defp mark_revoked_links(tree),
    do: %{tree | nodes: MarkRevokedDelegations.call(tree.nodes)}

  defp name_participants(nil), do: nil

  defp name_participants(tree),
    do: %{tree | nodes: NameDelegationParticipants.call(tree.nodes)}
end
