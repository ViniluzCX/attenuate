defmodule Attenuate.Tokens.NameDelegationParticipants do
  @moduledoc "Adds the display names of the participants that are registered."

  alias Attenuate.Identities
  alias Attenuate.Tokens.DelegationNode

  @spec call([DelegationNode.t()]) :: [DelegationNode.t()]
  def call(nodes) do
    nodes
    |> load_display_names()
    |> put_display_names(nodes)
  end

  defp load_display_names(nodes) do
    nodes
    |> Enum.flat_map(&[&1.issuer_did, &1.audience_did])
    |> Enum.uniq()
    |> Identities.identities_by_dids()
    |> Map.new(&{&1.did, &1.display_name})
  end

  defp put_display_names(names, nodes) do
    Enum.map(nodes, fn node ->
      %{node | issuer_name: names[node.issuer_did], audience_name: names[node.audience_did]}
    end)
  end
end
