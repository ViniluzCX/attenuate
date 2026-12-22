defmodule Attenuate.Authorization.Steps.RecordDecisionTest do
  use Attenuate.DataCase, async: true

  alias Attenuate.Authorization.{AuthorizationDecision, Request}
  alias Attenuate.Authorization.Steps.RecordDecision

  test "a request denied by an earlier step is still recorded" do
    request =
      %Request{
        requested_resource: "pix://accounts/123",
        requested_action: "transfer",
        request_context: %{},
        chain_hash: String.duplicate("a", 64)
      }
      |> Request.deny(:revocation_store_unavailable)

    assert RecordDecision.call(request) == request

    assert [decision] = Repo.all(AuthorizationDecision)
    assert decision.authorization_result == :denied
    assert decision.denial_reason == "revocation_store_unavailable"
  end
end
