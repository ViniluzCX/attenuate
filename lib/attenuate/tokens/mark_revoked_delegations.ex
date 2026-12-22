defmodule Attenuate.Tokens.MarkRevokedDelegations do
  @moduledoc """
  Which nodes are revoked now, themselves or through a link above. The nodes
  come with each parent before its children.
  """

  alias Attenuate.Revocations
  alias Attenuate.Tokens.DelegationNode

  @spec call([DelegationNode.t()]) :: [DelegationNode.t()]
  def call(nodes) do
    nodes
    |> look_up_revoked_jtis()
    |> mark_nodes(nodes)
  end

  # Parents too: the one above the first node may not be among them.
  defp look_up_revoked_jtis(nodes) do
    nodes
    |> Enum.flat_map(&[&1.jti, &1.parent_jti])
    |> Enum.reject(&is_nil/1)
    |> Enum.uniq()
    |> Revocations.revoked_among()
  end

  defp mark_nodes(:unavailable, nodes), do: Enum.map(nodes, &%{&1 | revocation: :unknown})

  defp mark_nodes({:ok, revoked_jtis}, nodes) do
    revoked = MapSet.new(revoked_jtis)

    nodes
    |> Enum.map_reduce(revoked, &mark_node(&1, &2, revoked))
    |> elem(0)
  end

  # `brought_down` are the jtis whose descendants are revoked.
  defp mark_node(node, brought_down, revoked) do
    cond do
      MapSet.member?(revoked, node.jti) ->
        {%{node | revocation: :revoked}, brought_down}

      MapSet.member?(brought_down, node.parent_jti) ->
        {%{node | revocation: :revoked_by_ancestor}, MapSet.put(brought_down, node.jti)}

      true ->
        {node, brought_down}
    end
  end
end
