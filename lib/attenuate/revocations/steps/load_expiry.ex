defmodule Attenuate.Revocations.Steps.LoadExpiry do
  @moduledoc "The expiry of a root issued here is known and prevails over the given one."

  alias Attenuate.Revocations.Revocation
  alias Attenuate.Tokens

  @spec call(Revocation.t()) :: Revocation.t()
  def call(%Revocation{halted?: true} = revocation), do: revocation

  def call(revocation) do
    case Tokens.issued_root_token(revocation.jti) do
      %{exp: exp} -> %{revocation | expires_at: exp}
      nil when is_nil(revocation.expires_at) -> Revocation.halt(revocation, :invalid_request)
      nil -> revocation
    end
  rescue
    error in [DBConnection.ConnectionError, Postgrex.Error] ->
      Revocation.store_unavailable(revocation, error)
  end
end
