defmodule AttenuateWeb.RecordedChainLiveTest do
  use AttenuateWeb.ConnCase, async: false

  import Attenuate.AuthorizationFixtures, only: [params: 1]
  import Attenuate.DecisionFixtures
  import Phoenix.LiveViewTest

  alias Attenuate.{Authorization, Repo, TestTokens}
  alias Attenuate.Authorization.AuthorizationDecision
  alias Attenuate.Identities.Identity
  alias Attenuate.Tokens.IssuedRootToken

  @moduletag :capture_log

  setup %{conn: conn} do
    [issuer, alice, bob] = for _ <- 1..3, do: TestTokens.key()
    root_jti = TestTokens.jti()
    root = TestTokens.sign(issuer, alice, jti: root_jti, limit: 100_000)

    identity =
      Repo.insert!(%Identity{did: issuer.did, display_name: "Issuer", identity_type: :issuer})

    holder = Repo.insert!(%Identity{did: alice.did, display_name: "Alice", identity_type: :user})

    Repo.insert!(%IssuedRootToken{
      jti: root_jti,
      issuer_id: identity.id,
      audience_id: holder.id,
      capabilities: [%{"with" => "pix://accounts/123", "can" => "transfer", "caveats" => []}],
      nbf: System.os_time(:second) - 60,
      exp: System.os_time(:second) + 3600
    })

    %{
      conn: with_dashboard_credentials(conn),
      alice: alice,
      bob: bob,
      root: root,
      root_jti: root_jti
    }
  end

  # The decision of a request that presents this token.
  defp decide(token) do
    %{chain_hash: chain_hash} = Authorization.authorize_request(params(token))

    Repo.get_by!(AuthorizationDecision, chain_hash: chain_hash)
  end

  defp detail(conn, decision) do
    {:ok, view, _html} = live(conn, ~p"/dashboard/decisions/#{decision.id}")
    view
  end

  test "a jti signed again with other capabilities does not change a decision", context do
    jti = TestTokens.jti()
    link = &TestTokens.sign(context.alice, context.bob, jti: jti, parent: context.root, limit: &1)

    first = decide(link.(20_000))
    second = decide(link.(55_000))

    second_view = detail(context.conn, second)
    assert has_element?(second_view, "#link-#{jti}", "55000")
    refute has_element?(second_view, "#link-#{jti}", "20000")
    refute has_element?(second_view, "#chain-rebuilt")

    assert has_element?(detail(context.conn, first), "#link-#{jti}", "20000")
  end

  test "a jti reused by another chain does not change a decision", context do
    jti = TestTokens.jti()
    carol = TestTokens.key()
    middle = TestTokens.sign(context.alice, context.bob, parent: context.root)

    decide(TestTokens.sign(context.alice, carol, jti: jti, parent: context.root, limit: 90_000))
    decision = decide(TestTokens.sign(context.bob, carol, jti: jti, parent: middle))

    view = detail(context.conn, decision)
    assert has_element?(view, "#link-#{context.root_jti}", "Alice")
    assert has_element?(view, "#link-#{jti}", context.bob.did)
    assert has_element?(view, "ol.chain li:nth-child(3) #link-#{jti}")
  end

  test "a jti repeated within a chain shows both links", context do
    jti = TestTokens.jti()
    middle = TestTokens.sign(context.alice, context.bob, jti: jti, parent: context.root)
    token = TestTokens.sign(context.bob, context.alice, jti: jti, parent: middle)

    view = detail(context.conn, decide(token))

    assert has_element?(view, "#link-#{jti}")
    assert has_element?(view, "#link-#{jti}-2")
  end

  test "a chain whose root was not issued here still marks positions", context do
    Repo.delete_all(IssuedRootToken)
    jti = TestTokens.jti()
    decision = decide(TestTokens.sign(context.alice, context.bob, jti: jti, parent: context.root))

    view = detail(context.conn, decision)

    assert has_element?(view, "#chain-without-root")
    assert has_element?(view, "#link-#{jti}")
    refute has_element?(view, "#full-tree")
  end

  test "an old decision says that its chain was rebuilt", context do
    old = decision(leaf_jti: context.root_jti)

    view = detail(context.conn, old)

    assert has_element?(view, "#chain-rebuilt")
    assert has_element?(view, "#link-#{context.root_jti}", "Alice")
  end
end
