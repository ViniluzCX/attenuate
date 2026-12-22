defmodule Attenuate.Authorization.AuthorizeRequest do
  @moduledoc "The pipeline that decides a request and records the decision."

  alias Attenuate.Authorization.Request
  alias Attenuate.Authorization.Steps

  @spec call(map()) :: Request.t()
  def call(params) do
    params
    |> Steps.BuildRequest.call()
    |> Steps.LoadTrustedIssuers.call()
    |> Steps.LoadRevokedJtis.call()
    |> Steps.VerifyChain.call()
    |> Steps.CollectVerifiedChain.call()
    |> Steps.RecordDecision.call()
    |> Steps.RecordDelegationLinks.call()
  end
end
