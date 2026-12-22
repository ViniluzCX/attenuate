defmodule Attenuate.Revocations.CacheTest do
  # Not async: the Redis outage is set in the application environment.
  use ExUnit.Case, async: false

  import Attenuate.AuthorizationFixtures, only: [stop_redis: 0]

  alias Attenuate.Revocations.Cache
  alias Attenuate.TestTokens

  @moduletag :capture_log

  test "a cached revocation is read back until it expires" do
    [cached, missing] = [TestTokens.jti(), TestTokens.jti()]
    expires_at = System.os_time(:second) + 60

    assert Cache.put(cached, expires_at) == :ok
    assert Cache.get_many([cached, missing]) == {:ok, ["1", nil]}
    assert Redix.command!(Attenuate.Redis, ["EXPIRETIME", Cache.key(cached)]) == expires_at
  end

  test "with Redis down, put only logs and get_many fails" do
    stop_redis()
    jti = TestTokens.jti()

    assert Cache.put(jti, System.os_time(:second) + 60) == :ok
    assert {:error, _} = Cache.get_many([jti])
  end
end
