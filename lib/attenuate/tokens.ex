defmodule Attenuate.Tokens do
  @moduledoc """
  Issues root tokens, signed with the key of the server's issuer.

  An issuance fails with one of these `issuance_error`s:

    * `:invalid_request`: the params are not an issuance, or the validity is in
      the past, empty or longer than the maximum.
    * `:issuer_unavailable`: the identity of the key is not a registered issuer,
      or its key is revoked.
    * `:unknown_audience`: the audience is not a registered identity.
    * a `denial_reason` of the spec: the verifier would reject the token.
    * `:store_unavailable`: Postgres failed. No token is handed out unrecorded.
    * `:signing_failed`: the NIF returned an error.
  """

  alias Attenuate.{Identities, Native, Repo, Storable}
  alias Attenuate.Tokens.{Issuance, IssuedRootToken}

  require Logger

  @doc """
  Runs the pipeline over `params`, a map with string keys: `"audience_did"`,
  `"capabilities"`, `"expires_at"` and, optionally, `"not_before"` (default: now).
  """
  @spec issue_root_token(map()) :: Issuance.t()
  def issue_root_token(params) do
    params
    |> build_issuance()
    |> load_issuer()
    |> load_audience()
    |> sign_token()
    |> record_token()
  end

  defp build_issuance(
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
      false -> halt(issuance, :invalid_request)
    end
  end

  defp build_issuance(_params), do: halt(%Issuance{}, :invalid_request)

  defp valid_validity?(%{not_before: not_before, expires_at: expires_at}, now)
       when is_integer(not_before) do
    max_ttl = Application.fetch_env!(:attenuate, :root_token_max_ttl_seconds)

    expires_at > now and expires_at > not_before and expires_at - not_before <= max_ttl
  end

  defp valid_validity?(_issuance, _now), do: false

  defp load_issuer(%Issuance{halted?: true} = issuance), do: issuance

  defp load_issuer(issuance) do
    case Native.signing_key_did(signing_seed()) do
      {:ok, did} -> put_issuer(issuance, Identities.trusted_root_issuer(did))
      {:error, _} -> halt(issuance, :signing_failed)
    end
  rescue
    error in [DBConnection.ConnectionError, Postgrex.Error] ->
      store_unavailable(issuance, error)
  end

  defp put_issuer(issuance, nil), do: halt(issuance, :issuer_unavailable)
  defp put_issuer(issuance, issuer), do: %{issuance | issuer: issuer}

  defp load_audience(%Issuance{halted?: true} = issuance), do: issuance

  defp load_audience(issuance) do
    case Identities.identity_by_did(issuance.audience_did) do
      nil -> halt(issuance, :unknown_audience)
      audience -> %{issuance | audience: audience}
    end
  rescue
    error in [DBConnection.ConnectionError, Postgrex.Error] ->
      store_unavailable(issuance, error)
  end

  defp sign_token(%Issuance{halted?: true} = issuance), do: issuance

  defp sign_token(issuance) do
    grant = %{
      audience: issuance.audience_did,
      capabilities_json: Jason.encode!(issuance.capabilities),
      not_before: issuance.not_before,
      expires_at: issuance.expires_at
    }

    case Native.issue_root(signing_seed(), grant) do
      {:ok, token} -> %{issuance | token: token}
      {:denied, denial_reason} -> halt(issuance, denial_reason)
      {:error, _} -> halt(issuance, :signing_failed)
    end
  end

  defp record_token(%Issuance{halted?: true} = issuance), do: issuance

  defp record_token(issuance) do
    # The token was just signed here, so its only link id can be trusted.
    case Native.chain_link_ids(issuance.token) do
      {:ok, [jti]} -> insert_token(%{issuance | jti: jti})
      _ -> halt(%{issuance | token: nil}, :signing_failed)
    end
  end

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
      store_unavailable(%{issuance | token: nil}, error)
  end

  defp signing_seed, do: Application.fetch_env!(:attenuate, :issuer_signing_seed)

  defp store_unavailable(issuance, error) do
    Logger.error("root token not issued: #{Exception.message(error)}")
    halt(issuance, :store_unavailable)
  end

  defp halt(issuance, issuance_error),
    do: %{issuance | issuance_error: issuance_error, halted?: true}
end
