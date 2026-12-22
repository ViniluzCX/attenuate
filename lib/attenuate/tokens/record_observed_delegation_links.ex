defmodule Attenuate.Tokens.RecordObservedDelegationLinks do
  @moduledoc """
  Inserts the links not seen before. A known `jti` keeps its first record.
  """

  alias Attenuate.{Repo, Storable}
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

  # A signer must not be able to keep a link out of the tree with a NUL character.
  defp build_observed_delegation_link_row(delegation_link, first_seen_at) do
    delegation_link
    |> Map.update!(:capabilities, &Storable.replace_nul_characters/1)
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
end
