defmodule Attenuate.Authorization.Steps.VerifyChain do
  @moduledoc "Hands the loaded data to the verification of the NIF."

  alias Attenuate.Authorization.Request
  alias Attenuate.Native

  @spec call(Request.t()) :: Request.t()
  def call(%Request{denial_reason: nil} = request) do
    request
    |> require_trusted_issuers()
    |> verify_chain_in_nif()
  end

  def call(request), do: request

  # `nil` issuers mean they could not be read.
  defp require_trusted_issuers(%Request{trusted_root_issuers: nil} = request),
    do: Request.deny(request, :trusted_issuers_unavailable)

  defp require_trusted_issuers(request), do: request

  defp verify_chain_in_nif(%Request{denial_reason: nil} = request) do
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
      {:accepted, capability, delegation_links} ->
        %{
          request
          | authorization_result: :accepted,
            granted_capability: capability,
            verified_delegation_links: delegation_links
        }

      {:denied, denial_reason, failed_link_index, delegation_links} ->
        Request.deny(
          %{
            request
            | failed_link_index: failed_link_index,
              verified_delegation_links: delegation_links
          },
          denial_reason
        )

      {:error, _} ->
        Request.deny(request, :verification_failed)
    end
  end

  defp verify_chain_in_nif(request), do: request
end
