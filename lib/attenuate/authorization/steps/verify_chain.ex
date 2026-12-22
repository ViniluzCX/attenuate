defmodule Attenuate.Authorization.Steps.VerifyChain do
  @moduledoc "Hands the loaded data to the verification of the NIF."

  alias Attenuate.Authorization.Request
  alias Attenuate.Native

  @spec call(Request.t()) :: Request.t()
  def call(%Request{denial_reason: nil, trusted_root_issuers: nil} = request),
    do: Request.deny(request, :trusted_issuers_unavailable)

  def call(%Request{denial_reason: nil} = request) do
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
        Request.deny(%{request | failed_link_index: failed_link_index}, denial_reason)

      {:error, _} ->
        Request.deny(request, :verification_failed)
    end
  end

  def call(request), do: request
end
