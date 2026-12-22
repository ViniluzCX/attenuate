defmodule Attenuate.Tokens.Steps.BuildIssuance do
  @moduledoc "Turns the params into an `Issuance`, checking the validity."

  alias Attenuate.Storable
  alias Attenuate.Tokens.Issuance

  @spec call(map()) :: Issuance.t()
  def call(
        %{"audience_did" => did, "capabilities" => capabilities, "expires_at" => expires_at} =
          params
      )
      when is_binary(did) and is_list(capabilities) and is_integer(expires_at) do
    now = System.os_time(:second)

    issuance = %Issuance{
      audience_did: did,
      capabilities: capabilities,
      not_before: Map.get(params, "not_before", now),
      expires_at: expires_at
    }

    valid? = Storable.storable?([did, capabilities]) and valid_validity?(issuance, now)

    case valid? do
      true -> issuance
      false -> Issuance.refuse(issuance, :invalid_request)
    end
  end

  def call(_params), do: Issuance.refuse(%Issuance{}, :invalid_request)

  defp valid_validity?(%{not_before: not_before, expires_at: expires_at}, now)
       when is_integer(not_before) do
    max_ttl = Application.fetch_env!(:attenuate, :root_token_max_ttl_seconds)

    expires_at > now and expires_at > not_before and expires_at - not_before <= max_ttl
  end

  defp valid_validity?(_issuance, _now), do: false
end
