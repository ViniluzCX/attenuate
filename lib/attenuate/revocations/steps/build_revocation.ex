defmodule Attenuate.Revocations.Steps.BuildRevocation do
  @moduledoc "Turns the params into a `Revocation`, checking their form."

  alias Attenuate.Revocations.Revocation
  alias Attenuate.Storable

  @max_safe_integer 9_007_199_254_740_991
  # The width of the column.
  @max_reason_length 255

  @spec call(map()) :: Revocation.t()
  def call(%{"jti" => jti, "revoked_by_did" => did, "revocation_reason" => reason} = params)
      when is_binary(jti) and is_binary(did) and is_binary(reason) do
    params
    |> build_revocation_from_params()
    |> refuse_invalid_revocation()
  end

  def call(_params), do: Revocation.refuse(%Revocation{}, :invalid_request)

  defp build_revocation_from_params(params) do
    %Revocation{
      jti: params["jti"],
      revoked_by_did: params["revoked_by_did"],
      revocation_reason: params["revocation_reason"],
      expires_at: params["expires_at"]
    }
  end

  defp refuse_invalid_revocation(revocation) do
    valid? =
      link_id?(revocation.jti) and
        Storable.storable?([revocation.revoked_by_did, revocation.revocation_reason]) and
        String.length(revocation.revocation_reason) in 1..@max_reason_length and
        expiry?(revocation.expires_at)

    case valid? do
      true -> revocation
      false -> Revocation.refuse(revocation, :invalid_request)
    end
  end

  # 16 bytes in base64url, canonical (section 4 of the spec).
  defp link_id?(jti) do
    case Base.url_decode64(jti, padding: false) do
      {:ok, <<bytes::binary-size(16)>>} -> Base.url_encode64(bytes, padding: false) == jti
      _ -> false
    end
  end

  defp expiry?(nil), do: true
  defp expiry?(expires_at), do: is_integer(expires_at) and expires_at in 1..@max_safe_integer
end
