defmodule Attenuate.Authorization.Steps.RecordDelegationLinks do
  @moduledoc """
  Records the delegated links of an authentic chain, for the delegation tree.
  Denied chains are recorded too, so this step has no `denial_reason` guard.
  """

  alias Attenuate.Authorization.Request
  alias Attenuate.Tokens

  require Logger

  @spec call(Request.t()) :: Request.t()
  def call(%Request{verified_delegation_links: []} = request), do: request
  def call(request), do: record_delegation_links(request)

  # The tree is not part of the decision: a failure is only logged.
  defp record_delegation_links(request) do
    Tokens.record_observed_delegation_links(request.verified_delegation_links)
    request
  rescue
    error in [DBConnection.ConnectionError, Postgrex.Error] ->
      Logger.error("delegation links not recorded: #{Exception.message(error)}")
      request
  end
end
