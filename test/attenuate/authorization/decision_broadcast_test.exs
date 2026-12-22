defmodule Attenuate.Authorization.DecisionBroadcastTest do
  # Not async: the outage is set in the application environment.
  use Attenuate.DataCase, async: false

  import Attenuate.AuthorizationFixtures
  import ExUnit.CaptureLog

  alias Attenuate.Authorization
  alias Attenuate.Authorization.AuthorizationDecision

  setup do
    chain()
  end

  test "a recorded decision is announced", %{token: token} do
    Authorization.subscribe_to_decisions()

    Authorization.authorize_request(params(token))

    assert_received :authorization_decision_recorded
  end

  test "a failed announcement changes neither the decision nor its record", %{token: token} do
    Application.put_env(:attenuate, :pubsub_server, :no_such_pubsub)
    on_exit(fn -> Application.delete_env(:attenuate, :pubsub_server) end)

    {request, log} = with_log(fn -> Authorization.authorize_request(params(token)) end)

    assert %{authorization_result: :accepted, denial_reason: nil} = request
    assert [%{authorization_result: :accepted}] = Repo.all(AuthorizationDecision)
    assert log =~ "decision not announced"
  end
end
