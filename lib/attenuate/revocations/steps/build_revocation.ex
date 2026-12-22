defmodule Attenuate.Revocations.Steps.BuildRevocation do
  @moduledoc "Turns the params into a `Revocation`, checking their form."

  alias Attenuate.Revocations.{Input, Revocation}

  @spec call(map()) :: Revocation.t()
  def call(params) do
    params
    |> cast_revocation_params()
    |> build_revocation()
  end

  defp cast_revocation_params(params), do: Input.cast_params(params)

  defp build_revocation({:ok, input}) do
    %Revocation{
      jti: input.jti,
      revoked_by_did: input.revoked_by_did,
      revocation_reason: input.revocation_reason,
      expires_at: input.expires_at
    }
  end

  defp build_revocation({:error, _invalid}),
    do: Revocation.refuse(%Revocation{}, :invalid_request)
end
