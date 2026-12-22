defmodule Attenuate.Authorization.Steps.RecordDelegationLinksTest do
  use Attenuate.DataCase, async: false

  import Attenuate.AuthorizationFixtures
  import ExUnit.CaptureLog

  alias Attenuate.{Authorization, TestTokens}
  alias Attenuate.Identities.Identity
  alias Attenuate.Tokens.ObservedDelegationLink

  @moduletag :capture_log

  # The issuer grants Alice, who delegates to Bob, who delegates to Carol.
  setup do
    [issuer, alice, bob, carol] = for _ <- 1..4, do: TestTokens.key()
    Repo.insert!(%Identity{did: issuer.did, display_name: "Issuer", identity_type: :issuer})

    [root_jti, middle_jti, leaf_jti] = for _ <- 1..3, do: TestTokens.jti()
    root = TestTokens.sign(issuer, alice, jti: root_jti, limit: 100_000)
    middle = TestTokens.sign(alice, bob, jti: middle_jti, parent: root, limit: 50_000)
    token = TestTokens.sign(bob, carol, jti: leaf_jti, parent: middle)

    %{
      issuer: issuer,
      alice: alice,
      bob: bob,
      carol: carol,
      root: root,
      middle: middle,
      token: token,
      root_jti: root_jti,
      middle_jti: middle_jti,
      leaf_jti: leaf_jti
    }
  end

  defp authorize(token, amount \\ 15_000),
    do: Authorization.authorize_request(params(token, amount))

  defp links, do: Repo.all(ObservedDelegationLink)
  defp links_by_jti, do: Map.new(links(), &{&1.jti, &1})

  test "an accepted chain records its delegated links, not the root", context do
    assert %{authorization_result: :accepted} = authorize(context.token)

    recorded = links_by_jti()
    assert Enum.sort(Map.keys(recorded)) == Enum.sort([context.middle_jti, context.leaf_jti])

    middle = recorded[context.middle_jti]
    assert middle.parent_jti == context.root_jti
    assert middle.issuer_did == context.alice.did
    assert middle.audience_did == context.bob.did
    assert middle.exp > System.os_time(:second)
    assert %DateTime{} = middle.first_seen_at

    assert middle.capabilities == [
             %{
               "with" => "pix://accounts/123",
               "can" => "transfer",
               "caveats" => [%{"field" => "amount_cents", "op" => "lte", "value" => 50_000}]
             }
           ]

    assert recorded[context.leaf_jti].parent_jti == context.middle_jti
  end

  test "the same request again changes nothing", context do
    authorize(context.token)
    first = links_by_jti()

    authorize(context.token)

    assert links_by_jti() == first
  end

  test "a chain denied after the signatures is recorded", context do
    assert %{denial_reason: :caveat_not_satisfied} = authorize(context.token, 30_000)
    assert length(links()) == 2
  end

  test "a link that widens its parent is recorded", context do
    widened = TestTokens.sign(context.bob, context.carol, parent: context.middle, limit: 90_000)

    assert %{denial_reason: :caveat_widened} = authorize(widened)
    assert length(links()) == 2
  end

  test "a chain with an invalid signature records nothing", context do
    [header, claims, _signature] = String.split(context.token, ".")
    signature = Base.url_encode64(:binary.copy(<<1>>, 64), padding: false)

    assert %{denial_reason: :invalid_signature} =
             authorize(Enum.join([header, claims, signature], "."))

    assert links() == []
  end

  test "an untrusted root issuer records nothing", context do
    Repo.delete_all(Identity)

    assert %{denial_reason: :untrusted_root_issuer} = authorize(context.token)
    assert links() == []
  end

  test "a link signed by someone who is not the parent's audience records nothing", context do
    grafted = TestTokens.sign(context.carol, context.bob, parent: context.root)

    assert %{denial_reason: :issuer_audience_mismatch} = authorize(grafted)
    assert links() == []
  end

  test "an unreadable token records nothing" do
    assert %{denial_reason: :malformed_token} = authorize("not a token")
    assert links() == []
  end

  test "a root token alone records nothing", context do
    assert %{authorization_result: :accepted} = authorize(context.root)
    assert links() == []
  end

  test "a NUL character does not keep a link out of the tree", context do
    capability = TestTokens.capability(20_000)
    note = %{field: "note", op: "eq", value: "a\0b"}
    capabilities = [%{capability | caveats: [note | capability.caveats]}]

    token =
      TestTokens.sign(context.bob, context.carol,
        parent: context.middle,
        capabilities: capabilities
      )

    assert %{denial_reason: :caveat_field_missing} = authorize(token)

    assert [%{"caveats" => caveats}] =
             Enum.find(links(), &(&1.issuer_did == context.bob.did)).capabilities

    assert %{"field" => "note", "op" => "eq", "value" => "a\uFFFDb"} in caveats
  end

  test "a database failure is logged and does not change the decision", context do
    # Rolled back with the test.
    Repo.query!("""
    ALTER TABLE observed_delegation_links
    ADD CONSTRAINT reject_every_link CHECK (false) NOT VALID
    """)

    {request, log} = with_log(fn -> authorize(context.token) end)

    assert %{authorization_result: :accepted, denial_reason: nil} = request
    assert request.granted_capability.can == "transfer"
    assert log =~ "delegation links not recorded"
    assert links() == []

    assert [%{authorization_result: :accepted}] =
             Repo.all(Attenuate.Authorization.AuthorizationDecision)
  end
end
