defmodule Attenuate.Tokens.Steps.LoadIssuer do
  @moduledoc "Loads the identity of the signing key, which must be a trusted issuer."

  alias Attenuate.{Identities, Native}
  alias Attenuate.Tokens.{Issuance, IssuerSigningSeed}

  @spec call(Issuance.t()) :: Issuance.t()
  def call(%Issuance{halted?: true} = issuance), do: issuance

  def call(issuance) do
    case Native.signing_key_did(IssuerSigningSeed.call()) do
      {:ok, did} -> put_issuer(issuance, Identities.trusted_root_issuer(did))
      {:error, _} -> Issuance.halt(issuance, :signing_failed)
    end
  rescue
    error in [DBConnection.ConnectionError, Postgrex.Error] ->
      Issuance.store_unavailable(issuance, error)
  end

  defp put_issuer(issuance, nil), do: Issuance.halt(issuance, :issuer_unavailable)
  defp put_issuer(issuance, issuer), do: %{issuance | issuer: issuer}
end
