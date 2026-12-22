defmodule Attenuate.Authorization.Steps.LoadRevokedJtis do
  @moduledoc "Reads the `jti`s of the chain and looks up which are revoked."

  alias Attenuate.Authorization.Request
  alias Attenuate.{Native, Revocations}

  @spec call(Request.t()) :: Request.t()
  def call(%Request{denial_reason: nil} = request) do
    request
    |> read_chain_link_ids()
    |> look_up_revocations()
  end

  def call(request), do: request

  defp read_chain_link_ids(request) do
    case Native.chain_link_ids(request.token) do
      {:ok, jtis} -> %{request | chain_jtis: jtis, leaf_jti: List.last(jtis)}
      {:error, _} -> Request.deny(request, :verification_failed)
    end
  end

  defp look_up_revocations(%Request{denial_reason: nil} = request) do
    case Revocations.revoked_among(request.chain_jtis) do
      {:ok, revoked_jtis} -> %{request | revoked_jtis: revoked_jtis}
      :unavailable -> Request.deny(request, :revocation_store_unavailable)
    end
  end

  defp look_up_revocations(request), do: request
end
