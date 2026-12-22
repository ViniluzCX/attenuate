defmodule Attenuate.Revocations.RevokedAmongTest do
  # Not async: the Redis outage is set in the application environment.
  use Attenuate.DataCase, async: false

  import Attenuate.AuthorizationFixtures, only: [stop_postgres: 0]

  alias Attenuate.Identities.Identity
  alias Attenuate.Revocations.{Cache, RevokedAmong, RevokedTokenLink}
  alias Attenuate.TestTokens

  @moduletag :capture_log

  setup do
    [cached, stored, neither] = [TestTokens.jti(), TestTokens.jti(), TestTokens.jti()]
    Cache.put(cached, System.os_time(:second) + 60)

    identity =
      Repo.insert!(%Identity{did: TestTokens.key().did, display_name: "T", identity_type: :user})

    Repo.insert!(%RevokedTokenLink{
      jti: stored,
      revoked_by_identity_id: identity.id,
      revocation_reason: "device lost"
    })

    %{cached: cached, stored: stored, neither: neither}
  end

  test "joins the cache hits with what Postgres has for the misses", context do
    assert RevokedAmong.call([context.stored, context.neither, context.cached]) ==
             {:ok, [context.cached, context.stored]}
  end

  test "with Postgres down, the cache hits stand", context do
    stop_postgres()

    assert RevokedAmong.call([context.stored, context.cached]) == {:ok, [context.cached]}
  end
end
