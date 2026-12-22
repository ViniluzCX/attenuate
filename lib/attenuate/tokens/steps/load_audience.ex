defmodule Attenuate.Tokens.Steps.LoadAudience do
  @moduledoc "Loads the identity that receives the token."

  alias Attenuate.Identities
  alias Attenuate.Tokens.Issuance

  @spec call(Issuance.t()) :: Issuance.t()
  def call(%Issuance{issuance_error: nil} = issuance), do: load_audience_by_did(issuance)
  def call(issuance), do: issuance

  defp load_audience_by_did(issuance) do
    case Identities.identity_by_did(issuance.audience_did) do
      nil -> Issuance.refuse(issuance, :unknown_audience)
      audience -> %{issuance | audience: audience}
    end
  rescue
    error in [DBConnection.ConnectionError, Postgrex.Error] ->
      Issuance.store_unavailable(issuance, error)
  end
end
