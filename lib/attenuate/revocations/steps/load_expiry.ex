defmodule Attenuate.Revocations.Steps.LoadExpiry do
  @moduledoc "The expiry of a root issued here is known and prevails over the given one."

  alias Attenuate.Revocations.Revocation
  alias Attenuate.Tokens

  @spec call(Revocation.t()) :: Revocation.t()
  def call(%Revocation{revocation_error: nil} = revocation) do
    revocation
    |> put_issued_root_expiry()
    |> refuse_without_expiry()
  end

  def call(revocation), do: revocation

  defp put_issued_root_expiry(revocation) do
    case Tokens.issued_root_token(revocation.jti) do
      %{exp: exp} -> %{revocation | expires_at: exp}
      nil -> revocation
    end
  rescue
    error in [DBConnection.ConnectionError, Postgrex.Error] ->
      Revocation.store_unavailable(revocation, error)
  end

  defp refuse_without_expiry(%Revocation{revocation_error: nil, expires_at: nil} = revocation),
    do: Revocation.refuse(revocation, :invalid_request)

  defp refuse_without_expiry(revocation), do: revocation
end
