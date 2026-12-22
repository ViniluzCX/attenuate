defmodule Attenuate.AuthorizationTest do
  # Not async: the Redis outage is set in the application environment.
  use Attenuate.DataCase, async: false

  import Attenuate.AuthorizationFixtures

  alias Attenuate.Authorization
  alias Attenuate.Authorization.AuthorizationDecision
  alias Attenuate.Identities.IdentitySigningKey
  alias Attenuate.Revocations
  alias Attenuate.Revocations.RevokedTokenLink

  @moduletag :capture_log

  setup do
    chain()
  end

  defp revoke_in_postgres_only(jti, identity) do
    Repo.insert!(%RevokedTokenLink{
      jti: jti,
      revoked_by_identity_id: identity.id,
      revocation_reason: "vazamento"
    })
  end

  defp decisions, do: Repo.all(AuthorizationDecision)

  test "accepts a valid chain and records the decision", context do
    request = Authorization.authorize_request(params(context.token))

    assert %{authorization_result: :accepted, denial_reason: nil, halted?: false} = request
    assert request.granted_capability.can == "transfer"

    assert [decision] = decisions()
    assert decision.authorization_result == :accepted
    assert decision.denial_reason == nil
    assert decision.failed_link_index == nil
    assert decision.chain_hash == request.chain_hash
    assert decision.leaf_jti == context.leaf_jti
    assert decision.requested_resource == "pix://accounts/123"
    assert decision.requested_action == "transfer"
    assert decision.request_context == %{"amount_cents" => 15_000}
  end

  test "records a denial with the reason and the link", context do
    request = Authorization.authorize_request(params(context.token, 30_000))

    assert %{
             authorization_result: :denied,
             denial_reason: :caveat_not_satisfied,
             failed_link_index: 1,
             halted?: true
           } = request

    assert [%{denial_reason: "caveat_not_satisfied", failed_link_index: 1}] = decisions()
  end

  test "records an unreadable token without a leaf jti" do
    request = Authorization.authorize_request(params("not a token"))

    assert request.denial_reason == :malformed_token
    assert [%{leaf_jti: nil, failed_link_index: nil}] = decisions()
  end

  test "denies an issuer that is not registered", context do
    Repo.delete!(context.identity)

    request = Authorization.authorize_request(params(context.token))

    assert %{denial_reason: :untrusted_root_issuer, failed_link_index: 0} = request
  end

  test "denies an issuer whose own key is revoked", context do
    Repo.insert!(%IdentitySigningKey{
      identity_id: context.identity.id,
      kid: context.issuer.kid,
      public_key: context.issuer.public_key,
      key_status: :revoked
    })

    request = Authorization.authorize_request(params(context.token))

    assert request.denial_reason == :untrusted_root_issuer
  end

  test "revocation is cached in Redis until the link expires", context do
    expires_at = System.os_time(:second) + 3600

    assert {:ok, _} =
             Revocations.revoke_link(
               context.root_jti,
               context.identity.id,
               "vazamento",
               expires_at
             )

    key = Revocations.cache_key(context.root_jti)
    assert key == "revoked_link:" <> context.root_jti
    assert Redix.command!(Attenuate.Redis, ["EXPIRETIME", key]) == expires_at

    request = Authorization.authorize_request(params(context.token))
    assert %{denial_reason: :token_revoked, failed_link_index: 0} = request
  end

  test "denies a revocation that the cache does not have", context do
    revoke_in_postgres_only(context.leaf_jti, context.identity)

    request = Authorization.authorize_request(params(context.token))

    assert %{denial_reason: :token_revoked, failed_link_index: 1} = request
  end

  test "with Redis down, Postgres answers", context do
    stop_redis()

    assert %{authorization_result: :accepted} =
             Authorization.authorize_request(params(context.token))

    revoke_in_postgres_only(context.root_jti, context.identity)

    assert %{denial_reason: :token_revoked, failed_link_index: 0} =
             Authorization.authorize_request(params(context.token))
  end

  test "with Redis and Postgres down, denies as revocation store unavailable", context do
    stop_redis()
    stop_postgres()

    request = Authorization.authorize_request(params(context.token))

    assert %{
             authorization_result: :denied,
             denial_reason: :revocation_store_unavailable,
             failed_link_index: nil,
             granted_capability: nil
           } = request
  end

  test "with only Postgres down, denies for lack of trusted issuers", context do
    stop_postgres()

    request = Authorization.authorize_request(params(context.token))
    restart_postgres()

    assert request.denial_reason == :trusted_issuers_unavailable
    assert decisions() == []
  end

  test "params that are not a request are not recorded", context do
    valid = params(context.token)

    for invalid <- [
          Map.delete(valid, "requested_action"),
          %{valid | "requested_resource" => 1},
          %{valid | "request_context" => []},
          %{valid | "request_context" => %{"note" => ["a\0b"]}}
        ] do
      assert %{denial_reason: :invalid_request} = Authorization.authorize_request(invalid)
    end

    assert decisions() == []
  end

  test "the chain link ids are read from the root to the leaf", context do
    assert Attenuate.Native.chain_link_ids(context.token) ==
             {:ok, [context.root_jti, context.leaf_jti]}

    assert Attenuate.Native.chain_link_ids("not a token") == {:ok, []}
    assert Attenuate.Native.chain_link_ids(<<0xFF>>) == {:ok, []}
    assert Attenuate.Native.chain_link_ids(1) == {:error, :invalid_argument}
  end
end
