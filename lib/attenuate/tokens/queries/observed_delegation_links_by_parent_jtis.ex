defmodule Attenuate.Tokens.Queries.ObservedDelegationLinksByParentJtis do
  @moduledoc "The links delegated from any of `parent_jtis`, first seen first."

  import Ecto.Query

  alias Attenuate.Repo
  alias Attenuate.Tokens.ObservedDelegationLink

  @spec call(%{parent_jtis: [String.t()], limit: pos_integer()}) :: [ObservedDelegationLink.t()]
  def call(request), do: Repo.all(links_query(request))

  defp links_query(%{parent_jtis: parent_jtis, limit: limit}) do
    from link in ObservedDelegationLink,
      where: link.parent_jti in ^parent_jtis,
      order_by: [asc: link.first_seen_at, asc: link.jti],
      limit: ^limit
  end
end
