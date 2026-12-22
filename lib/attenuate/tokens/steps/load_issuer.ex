defmodule Attenuate.Tokens.Steps.LoadIssuer do
  @moduledoc "Loads the identity of the signing key, which must be a trusted issuer."

  alias Attenuate.{Identities, Native}
  alias Attenuate.Tokens.{Issuance, IssuerSigningSeed}

  @spec call(Issuance.t()) :: Issuance.t()
  def call(%Issuance{issuance_error: nil} = issuance), do: load_issuer_by_did(issuance)
  def call(issuance), do: issuance

  defp load_issuer_by_did(issuance) do
    case Native.signing_key_did(IssuerSigningSeed.call()) do
      {:ok, did} -> put_issuer(issuance, Identities.trusted_root_issuer(did))
      {:error, _} -> Issuance.refuse(issuance, :signing_failed)
    end
  rescue
    error in [DBConnection.ConnectionError, Postgrex.Error] ->
      Issuance.store_unavailable(issuance, error)
  end

  defp put_issuer(issuance, nil), do: Issuance.refuse(issuance, :issuer_unavailable)
  defp put_issuer(issuance, issuer), do: %{issuance | issuer: issuer}
end
