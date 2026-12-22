defmodule Attenuate.Tokens.RecordObservedDelegationLinks do
  @moduledoc """
  Inserts the links not seen before. A known `jti` keeps its first record.
  """

  alias Attenuate.Repo
  alias Attenuate.Tokens.ObservedDelegationLink

  @spec call([Attenuate.Native.delegation_link()]) :: non_neg_integer()
  def call(delegation_links) do
    delegation_links
    |> build_observed_delegation_link_rows()
    |> insert_new_observed_delegation_links()
  end

  defp build_observed_delegation_link_rows(delegation_links) do
    first_seen_at = DateTime.utc_now()

    Enum.map(delegation_links, &build_observed_delegation_link_row(&1, first_seen_at))
  end

  defp build_observed_delegation_link_row(delegation_link, first_seen_at) do
    delegation_link
    |> Map.update!(:capabilities, &replace_nul_characters/1)
    |> Map.put(:first_seen_at, first_seen_at)
  end

  defp insert_new_observed_delegation_links(rows) do
    {inserted, nil} =
      Repo.insert_all(ObservedDelegationLink, rows,
        on_conflict: :nothing,
        conflict_target: :jti
      )

    inserted
  end

  # Postgres stores no NUL character, and a signer must not be able to keep a link
  # out of the tree by putting one in a capability.
  defp replace_nul_characters(text) when is_binary(text),
    do: String.replace(text, <<0>>, "\uFFFD")

  defp replace_nul_characters(list) when is_list(list),
    do: Enum.map(list, &replace_nul_characters/1)

  defp replace_nul_characters(%{} = map),
    do: Map.new(map, fn {key, value} -> {key, replace_nul_characters(value)} end)

  defp replace_nul_characters(other), do: other
end
