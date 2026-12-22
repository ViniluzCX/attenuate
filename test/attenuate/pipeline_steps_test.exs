defmodule Attenuate.PipelineStepsTest do
  use ExUnit.Case, async: true

  alias Attenuate.Authorization.Request
  alias Attenuate.Authorization.Steps, as: AuthorizationSteps
  alias Attenuate.Revocations.Revocation
  alias Attenuate.Revocations.Steps, as: RevocationSteps
  alias Attenuate.Tokens.Issuance
  alias Attenuate.Tokens.Steps, as: TokenSteps

  test "the build steps halt params of the wrong shape" do
    assert %{halted?: true, denial_reason: :invalid_request} =
             AuthorizationSteps.BuildRequest.call(%{})

    assert %{halted?: true, revocation_error: :invalid_request} =
             RevocationSteps.BuildRevocation.call(%{})

    assert %{halted?: true, issuance_error: :invalid_request} =
             TokenSteps.BuildIssuance.call(%{})
  end

  # None of these reaches a store or the NIF: the process has no sandbox.
  test "a halted pipeline is left as it is by the following steps" do
    request = Request.halt(%Request{}, :verification_failed)

    for step <- [
          AuthorizationSteps.LoadTrustedIssuers,
          AuthorizationSteps.LoadRevokedJtis,
          AuthorizationSteps.VerifyChain
        ] do
      assert step.call(request) == request
    end

    revocation = Revocation.halt(%Revocation{}, :invalid_request)

    for step <- [
          RevocationSteps.LoadRevoker,
          RevocationSteps.LoadExpiry,
          RevocationSteps.StoreRevocation
        ] do
      assert step.call(revocation) == revocation
    end

    issuance = Issuance.halt(%Issuance{}, :invalid_request)

    for step <- [
          TokenSteps.LoadIssuer,
          TokenSteps.LoadAudience,
          TokenSteps.SignToken,
          TokenSteps.RecordToken
        ] do
      assert step.call(issuance) == issuance
    end
  end
end
