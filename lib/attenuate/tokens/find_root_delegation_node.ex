defmodule Attenuate.Tokens.FindRootDelegationNode do
  @moduledoc "The node of a root token issued here, or `nil`."

  alias Attenuate.Identities
  alias Attenuate.Storable
  alias Attenuate.Tokens.DelegationNode
  alias Attenuate.Tokens.Queries.IssuedRootTokenByJti

  @spec call(String.t()) :: DelegationNode.t() | nil
  def call(jti) do
    jti
    |> fetch_issued_root_token()
    |> build_root_node()
  end

  # The `jti` may come from a URL.
  defp fetch_issued_root_token(jti) do
    case Storable.storable?(jti) do
      true -> IssuedRootTokenByJti.call(jti)
      false -> nil
    end
  end

  defp build_root_node(nil), do: nil

  defp build_root_node(token) do
    identities =
      [token.issuer_id, token.audience_id]
      |> Identities.identities_by_ids()
      |> Map.new(&{&1.id, &1})

    DelegationNode.from_root_token(
      token,
      Map.fetch!(identities, token.issuer_id),
      Map.fetch!(identities, token.audience_id)
    )
  end
end
