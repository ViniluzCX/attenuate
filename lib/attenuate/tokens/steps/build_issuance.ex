defmodule Attenuate.Tokens.Steps.BuildIssuance do
  @moduledoc "Turns the params into an `Issuance`, checking the validity."

  alias Attenuate.Tokens.{Input, Issuance}

  @spec call(map()) :: Issuance.t()
  def call(params) do
    params
    |> cast_issuance_params()
    |> build_issuance()
  end

  defp cast_issuance_params(params), do: Input.cast_params(params)

  # One reading of the clock serves the default `not_before` and the check.
  defp build_issuance({:ok, input}) do
    now = System.os_time(:second)

    %Issuance{
      audience_did: input.audience_did,
      capabilities: input.capabilities,
      not_before: default_not_before(input.not_before, now),
      expires_at: input.expires_at
    }
    |> refuse_outside_validity_window(now)
  end

  defp build_issuance({:error, _invalid}), do: Issuance.refuse(%Issuance{}, :invalid_request)

  defp default_not_before(nil, now), do: now
  defp default_not_before(not_before, _now), do: not_before

  defp refuse_outside_validity_window(issuance, now) do
    case allowed_validity_window?(issuance, now) do
      true -> issuance
      false -> Issuance.refuse(issuance, :invalid_request)
    end
  end

  defp allowed_validity_window?(%{not_before: not_before, expires_at: expires_at}, now) do
    max_ttl = Application.fetch_env!(:attenuate, :root_token_max_ttl_seconds)

    expires_at > now and expires_at > not_before and expires_at - not_before <= max_ttl
  end
end
