defmodule Attenuate.Tokens.Steps.SignToken do
  @moduledoc "Signs the root token in the NIF."

  alias Attenuate.Native
  alias Attenuate.Tokens.{Issuance, IssuerSigningSeed}

  @spec call(Issuance.t()) :: Issuance.t()
  def call(%Issuance{issuance_error: nil} = issuance), do: sign_root_token(issuance)
  def call(issuance), do: issuance

  defp sign_root_token(issuance) do
    grant = %{
      audience: issuance.audience_did,
      capabilities_json: Jason.encode!(issuance.capabilities),
      not_before: issuance.not_before,
      expires_at: issuance.expires_at
    }

    case Native.issue_root(IssuerSigningSeed.call(), grant) do
      {:ok, token} -> %{issuance | token: token}
      {:denied, denial_reason} -> Issuance.refuse(issuance, denial_reason)
      {:error, _} -> Issuance.refuse(issuance, :signing_failed)
    end
  end
end
