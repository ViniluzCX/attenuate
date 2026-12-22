defmodule Attenuate.RevocationsTest do
  # Not async: the Redis outage is set in the application environment.
  use Attenuate.DataCase, async: false

  import Attenuate.AuthorizationFixtures, only: [stop_postgres: 0, stop_redis: 0]
  import Attenuate.IssuanceFixtures

  alias Attenuate.{Revocations, TestTokens, Tokens}
  alias Attenuate.Revocations.RevokedTokenLink

  @moduletag :capture_log

  setup do
    context = registered()
    Map.put(context, :jti, TestTokens.jti())
  end

  defp revoke(context, overrides \\ %{}),
    do: Revocations.revoke(revocation_params(context.jti, context.alice.did, overrides))

  defp cached_until(jti),
    do: Redix.command!(Attenuate.Redis, ["EXPIRETIME", Revocations.cache_key(jti)])

  test "records in Postgres and caches until the expiry", context do
    expires_at = System.os_time(:second) + 600

    assert %{revocation_error: nil, already_revoked?: false} =
             revoke(context, %{"expires_at" => expires_at})

    assert [%{jti: jti, revocation_reason: "device lost"}] = Repo.all(RevokedTokenLink)
    assert jti == context.jti
    assert cached_until(context.jti) == expires_at
  end

  test "revoking again keeps the first record", context do
    assert %{revoked_link: first} = revoke(context)

    assert %{revocation_error: nil, already_revoked?: true, revoked_link: second} =
             revoke(context, %{"revocation_reason" => "other"})

    assert second.inserted_at == first.inserted_at
    assert [%{revocation_reason: "device lost"}] = Repo.all(RevokedTokenLink)
  end

  test "a root issued here needs no expires_at, and its own prevails", context do
    issuance = Tokens.issue_root_token(issuance_params(context.alice.did))

    params = revocation_params(issuance.jti, context.alice.did)

    assert %{revocation_error: nil} = Revocations.revoke(Map.delete(params, "expires_at"))
    assert cached_until(issuance.jti) == issuance.expires_at
  end

  test "stays revoked with Redis down", context do
    stop_redis()

    assert %{revocation_error: nil} = revoke(context)
    assert Revocations.revoked_among([context.jti]) == {:ok, [context.jti]}
  end

  test "fails with Postgres down", context do
    stop_postgres()

    assert %{revocation_error: :store_unavailable} = revoke(context)
  end

  test "refuses an unknown revoker", context do
    params = revocation_params(context.jti, TestTokens.key().did)

    assert %{revocation_error: :unknown_revoker} = Revocations.revoke(params)
    assert Repo.all(RevokedTokenLink) == []
  end

  test "refuses params that are not a revocation", context do
    for overrides <- [
          %{"jti" => "short"},
          %{"jti" => 1},
          %{"revocation_reason" => ""},
          %{"revocation_reason" => String.duplicate("a", 256)},
          %{"revocation_reason" => "a\0b"},
          %{"expires_at" => "soon"},
          %{"expires_at" => 0},
          # Not a root issued here: the expiry is unknown.
          %{"expires_at" => nil}
        ] do
      assert %{revocation_error: :invalid_request} = revoke(context, overrides)
    end

    assert Repo.all(RevokedTokenLink) == []
  end
end
