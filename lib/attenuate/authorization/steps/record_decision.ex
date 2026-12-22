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

  def call(request) do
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
    do: Request.deny(%{request | granted_capability: nil}, :audit_unavailable)

  defp unrecorded(request), do: request
end
