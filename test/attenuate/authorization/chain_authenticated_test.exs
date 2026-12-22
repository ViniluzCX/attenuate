defmodule Attenuate.Authorization.ChainAuthenticatedTest do
  use ExUnit.Case, async: true

  alias Attenuate.Authorization
  alias Attenuate.Authorization.AuthorizationDecision

  defp denied(denial_reason),
    do: %AuthorizationDecision{authorization_result: :denied, denial_reason: denial_reason}

  test "accepted chains and those denied after authentication" do
    assert Authorization.chain_authenticated?(%AuthorizationDecision{
             authorization_result: :accepted
           })

    for reason <- ~w(caveat_widened token_expired token_revoked caveat_not_satisfied) do
      assert Authorization.chain_authenticated?(denied(reason)), reason
    end
  end

  test "not those denied before or without verification" do
    for reason <- ~w(malformed_token unknown_operator malformed_caveat chain_too_deep
          invalid_header invalid_signature untrusted_root_issuer issuer_audience_mismatch
          revocation_store_unavailable trusted_issuers_unavailable verification_failed) do
      refute Authorization.chain_authenticated?(denied(reason)), reason
    end
  end
end
