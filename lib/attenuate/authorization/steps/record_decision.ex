defmodule Attenuate.Authorization.Steps.RecordDecision do
  @moduledoc """
  Records the decision for audit. Denials are recorded too, so this step has no
  `denial_reason` guard.
  """

  alias Attenuate.Authorization.{AuthorizationDecision, Request}
  alias Attenuate.Repo

  require Logger

  @spec call(Request.t()) :: Request.t()
  def call(%Request{denial_reason: :invalid_request} = request), do: request
  def call(request), do: insert_authorization_decision(request)

  defp insert_authorization_decision(request) do
    Repo.insert!(%AuthorizationDecision{
      chain_hash: request.chain_hash,
      leaf_jti: request.leaf_jti,
      requested_resource: request.requested_resource,
      requested_action: request.requested_action,
      request_context: request.request_context,
      authorization_result: request.authorization_result,
      denial_reason: denial_reason_text(request.denial_reason),
      failed_link_index: request.failed_link_index,
      verified_chain: request.verified_chain
    })

    Attenuate.Authorization.DecisionBroadcast.announce()

    request
  rescue
    error in [DBConnection.ConnectionError, Postgrex.Error] ->
      Logger.error("decision not recorded: #{Exception.message(error)}")
      deny_unrecorded_acceptance(request)
  end

  defp denial_reason_text(nil), do: nil
  defp denial_reason_text(denial_reason), do: Atom.to_string(denial_reason)

  # Nothing is authorized without its audit record. A denial stays as it was.
  defp deny_unrecorded_acceptance(%Request{authorization_result: :accepted} = request),
    do: Request.deny(%{request | granted_capability: nil}, :audit_unavailable)

  defp deny_unrecorded_acceptance(request), do: request
end
