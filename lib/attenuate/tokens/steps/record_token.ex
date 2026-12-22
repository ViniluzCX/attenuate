defmodule Attenuate.Tokens.Steps.RecordToken do
  @moduledoc "Records the token. No token is handed out unrecorded."

  alias Attenuate.{Native, Repo}
  alias Attenuate.Tokens.{Issuance, IssuedRootToken}

  @spec call(Issuance.t()) :: Issuance.t()
  def call(%Issuance{issuance_error: nil} = issuance) do
    # The token was just signed here, so its only link id can be trusted.
    case Native.chain_link_ids(issuance.token) do
      {:ok, [jti]} -> insert_token(%{issuance | jti: jti})
      _ -> Issuance.refuse(%{issuance | token: nil}, :signing_failed)
    end
  end

  def call(issuance), do: issuance

  defp insert_token(issuance) do
    Repo.insert!(%IssuedRootToken{
      jti: issuance.jti,
      issuer_id: issuance.issuer.id,
      audience_id: issuance.audience.id,
      capabilities: issuance.capabilities,
      nbf: issuance.not_before,
      exp: issuance.expires_at
    })

    issuance
  rescue
    error in [DBConnection.ConnectionError, Postgrex.Error] ->
      Issuance.store_unavailable(%{issuance | token: nil}, error)
  end
end
