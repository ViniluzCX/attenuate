defmodule Attenuate.PipelineStepsTest do
  use ExUnit.Case, async: true

  alias Attenuate.Authorization.Request
  alias Attenuate.Authorization.Steps, as: AuthorizationSteps
  alias Attenuate.Revocations.Revocation
  alias Attenuate.Revocations.Steps, as: RevocationSteps
  alias Attenuate.Tokens.Issuance
  alias Attenuate.Tokens.Steps, as: TokenSteps

  test "the build steps reject params of the wrong shape" do
    assert %{denial_reason: :invalid_request} =
             AuthorizationSteps.BuildRequest.call(%{})

    assert %{revocation_error: :invalid_request} =
             RevocationSteps.BuildRevocation.call(%{})

    assert %{issuance_error: :invalid_request} =
             TokenSteps.BuildIssuance.call(%{})
  end

  # None of these reaches a store or the NIF: the process has no sandbox.
  test "a failed pipeline is left as it is by the following steps" do
    request = Request.deny(%Request{}, :verification_failed)

    for step <- [
          AuthorizationSteps.LoadTrustedIssuers,
          AuthorizationSteps.LoadRevokedJtis,
          AuthorizationSteps.VerifyChain
        ] do
      assert step.call(request) == request
    end

    revocation = Revocation.refuse(%Revocation{}, :invalid_request)

    for step <- [
          RevocationSteps.LoadRevoker,
          RevocationSteps.LoadExpiry,
          RevocationSteps.StoreRevocation
        ] do
      assert step.call(revocation) == revocation
    end

    issuance = Issuance.refuse(%Issuance{}, :invalid_request)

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
