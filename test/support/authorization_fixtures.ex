defmodule Attenuate.AuthorizationFixtures do
  @moduledoc "A trusted issuer, a two link chain and the outages of each store."

  import ExUnit.Callbacks

  alias Attenuate.Identities.Identity
  alias Attenuate.{Repo, TestTokens}

  @doc "The issuer grants Alice 100000, who delegates 20000 to Bob."
  def chain do
    [issuer, alice, bob] = for _ <- 1..3, do: TestTokens.key()
    [root_jti, leaf_jti] = [TestTokens.jti(), TestTokens.jti()]

    identity =
      Repo.insert!(%Identity{did: issuer.did, display_name: "Emissor", identity_type: :issuer})

    root = TestTokens.sign(issuer, alice, jti: root_jti, limit: 100_000)
    token = TestTokens.sign(alice, bob, jti: leaf_jti, parent: root)

    %{issuer: issuer, identity: identity, token: token, root_jti: root_jti, leaf_jti: leaf_jti}
  end

  def params(token, amount \\ 15_000) do
    %{
      "token" => token,
      "requested_resource" => "pix://accounts/123",
      "requested_action" => "transfer",
      "request_context" => %{"amount_cents" => amount}
    }
  end

  @doc "Points the revocation cache to a port where nothing listens."
  def stop_redis do
    start_supervised!({Redix, {"redis://localhost:1", [name: :unreachable_redis]}})
    Application.put_env(:attenuate, :redis_connection, :unreachable_redis)
    on_exit(fn -> Application.delete_env(:attenuate, :redis_connection) end)
  end

  @doc "Makes every query of the calling process go to a Postgres that is down."
  def stop_postgres do
    start_supervised!(
      {Repo,
       name: :unreachable_repo,
       port: 1,
       pool: DBConnection.ConnectionPool,
       pool_size: 1,
       queue_target: 20,
       queue_interval: 40,
       log: false}
    )

    Repo.put_dynamic_repo(:unreachable_repo)
  end

  @doc "Queries go back to the test database."
  def restart_postgres, do: Repo.put_dynamic_repo(Repo)
end
