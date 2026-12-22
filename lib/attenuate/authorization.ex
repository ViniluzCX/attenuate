defmodule Attenuate.Authorization do
  @moduledoc """
  Decides whether a chain of capability tokens authorizes a request, and records
  the decision.

  Besides the `denial_reason`s of `spec/token-format.md`, a request can be denied
  for reasons outside the token:

    * `:invalid_request`: the params are not a request. Not recorded.
    * `:revocation_store_unavailable`: neither Redis nor Postgres can tell which
      links are revoked.
    * `:trusted_issuers_unavailable`: the trusted issuers cannot be read.
    * `:audit_unavailable`: the request was accepted, but the decision could not
      be recorded.
    * `:verification_failed`: the NIF returned an error.

  Every one of them denies.
  """

  alias Attenuate.Authorization.{AuthorizationDecision, Request}
  alias Attenuate.{Identities, Native, Repo, Revocations}

  require Logger

  @doc """
  Runs the pipeline over `params`, a map with string keys: `"token"`,
  `"requested_resource"`, `"requested_action"` and `"request_context"`.
  """
  @spec authorize_request(map()) :: Request.t()
  def authorize_request(params) do
    params
    |> build_request()
    |> load_trusted_issuers()
    |> load_revoked_jtis()
    |> verify_chain()
    |> record_decision()
  end

  defp build_request(
         %{
           "token" => token,
           "requested_resource" => resource,
           "requested_action" => action,
           "request_context" => context
         } = params
       )
       when is_binary(token) and is_binary(resource) and is_binary(action) and is_map(context) do
    request = %Request{
      token: token,
      requested_resource: resource,
      requested_action: action,
      request_context: context,
      verification_time: System.os_time(:second),
      chain_hash: Base.encode16(:crypto.hash(:sha256, token), case: :lower)
    }

    params
    |> Map.take(["requested_resource", "requested_action", "request_context"])
    |> storable?()
    |> case do
      true -> request
      false -> halt(request, :invalid_request)
    end
  end

  defp build_request(_params), do: halt(%Request{}, :invalid_request)

  # Postgres stores no NUL character: such a request could not be audited.
  defp storable?(text) when is_binary(text), do: not String.contains?(text, <<0>>)
  defp storable?(list) when is_list(list), do: Enum.all?(list, &storable?/1)

  defp storable?(map) when is_map(map),
    do: Enum.all?(map, fn {key, value} -> storable?(key) and storable?(value) end)

  defp storable?(_other), do: true

  defp load_trusted_issuers(%Request{halted?: true} = request), do: request

  # A failure does not halt yet: the revocation step still has to run, so that an
  # outage of both stores is reported as such.
  defp load_trusted_issuers(request) do
    %{request | trusted_root_issuers: Identities.trusted_root_issuer_dids()}
  rescue
    error in [DBConnection.ConnectionError, Postgrex.Error] ->
      Logger.error("trusted issuers unavailable: #{Exception.message(error)}")
      %{request | trusted_root_issuers: nil}
  end

  defp load_revoked_jtis(%Request{halted?: true} = request), do: request

  defp load_revoked_jtis(request) do
    case Native.chain_link_ids(request.token) do
      {:ok, jtis} ->
        look_up_revocations(%{request | chain_jtis: jtis, leaf_jti: List.last(jtis)})

      {:error, _} ->
        halt(request, :verification_failed)
    end
  end

  defp look_up_revocations(request) do
    case Revocations.revoked_among(request.chain_jtis) do
      {:ok, revoked_jtis} -> %{request | revoked_jtis: revoked_jtis}
      :unavailable -> halt(request, :revocation_store_unavailable)
    end
  end

  defp verify_chain(%Request{halted?: true} = request), do: request

  defp verify_chain(%Request{trusted_root_issuers: nil} = request),
    do: halt(request, :trusted_issuers_unavailable)

  defp verify_chain(request) do
    nif_request = %{
      with: request.requested_resource,
      can: request.requested_action,
      context: request.request_context
    }

    request.token
    |> Native.verify_chain(
      nif_request,
      request.trusted_root_issuers,
      request.revoked_jtis,
      request.verification_time
    )
    |> case do
      {:accepted, capability} ->
        %{request | authorization_result: :accepted, granted_capability: capability}

      {:denied, denial_reason, failed_link_index} ->
        halt(%{request | failed_link_index: failed_link_index}, denial_reason)

      {:error, _} ->
        halt(request, :verification_failed)
    end
  end

  # Runs for halted requests too: denials are audited.
  defp record_decision(%Request{denial_reason: :invalid_request} = request), do: request

  defp record_decision(request) do
    Repo.insert!(%AuthorizationDecision{
      chain_hash: request.chain_hash,
      leaf_jti: request.leaf_jti,
      requested_resource: request.requested_resource,
      requested_action: request.requested_action,
      request_context: request.request_context,
      authorization_result: request.authorization_result,
      denial_reason: request.denial_reason && Atom.to_string(request.denial_reason),
      failed_link_index: request.failed_link_index
    })

    request
  rescue
    error in [DBConnection.ConnectionError, Postgrex.Error] ->
      Logger.error("decision not recorded: #{Exception.message(error)}")
      unrecorded(request)
  end

  # Nothing is authorized without its audit record. A denial stays as it was.
  defp unrecorded(%Request{authorization_result: :accepted} = request),
    do: halt(%{request | granted_capability: nil}, :audit_unavailable)

  defp unrecorded(request), do: request

  defp halt(request, denial_reason) do
    %{request | authorization_result: :denied, denial_reason: denial_reason, halted?: true}
  end
end
