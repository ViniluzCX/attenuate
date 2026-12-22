defmodule Attenuate.Authorization.Steps.CollectVerifiedChainTest do
  use Attenuate.DataCase, async: false

  import Attenuate.AuthorizationFixtures

  alias Attenuate.{Authorization, TestTokens}
  alias Attenuate.Authorization.AuthorizationDecision
  alias Attenuate.Identities.Identity

  @moduletag :capture_log

  setup do
    [issuer, alice, bob] = for _ <- 1..3, do: TestTokens.key()
    Repo.insert!(%Identity{did: issuer.did, display_name: "Issuer", identity_type: :issuer})

    [root_jti, leaf_jti] = [TestTokens.jti(), TestTokens.jti()]
    root = TestTokens.sign(issuer, alice, jti: root_jti, limit: 100_000)
    token = TestTokens.sign(alice, bob, jti: leaf_jti, parent: root)

    %{alice: alice, bob: bob, root: root, token: token, root_jti: root_jti, leaf_jti: leaf_jti}
  end

  defp recorded_chain(token, amount \\ 15_000) do
    request = Authorization.authorize_request(params(token, amount))
    [decision] = Repo.all(AuthorizationDecision)

    {request, decision.verified_chain}
  end

  test "an accepted decision records the chain from the root to the leaf", context do
    assert {%{authorization_result: :accepted}, [root, leaf]} = recorded_chain(context.token)

    assert root == %{"jti" => context.root_jti}
    assert leaf["jti"] == context.leaf_jti
    assert leaf["parent_jti"] == context.root_jti
    assert leaf["issuer_did"] == context.alice.did
    assert leaf["audience_did"] == context.bob.did
    assert [%{"can" => "transfer", "caveats" => [%{"value" => 20_000}]}] = leaf["capabilities"]
    assert is_integer(leaf["exp"])
  end

  test "a denial after authentication records it too", context do
    assert {%{denial_reason: :caveat_not_satisfied}, [_, _]} =
             recorded_chain(context.token, 30_000)
  end

  test "a root alone is recorded when it was authenticated", context do
    assert {%{authorization_result: :accepted}, [%{"jti" => jti}]} = recorded_chain(context.root)
    assert jti == context.root_jti
  end

  test "a denial before authentication records no chain", context do
    [header, claims, _signature] = String.split(context.token, ".")
    signature = Base.url_encode64(:binary.copy(<<1>>, 64), padding: false)
    forged = Enum.join([header, claims, signature], ".")

    assert {%{denial_reason: :invalid_signature}, nil} = recorded_chain(forged)
  end

  test "an untrusted root alone records no chain", context do
    Repo.delete_all(Identity)

    assert {%{denial_reason: :untrusted_root_issuer}, nil} = recorded_chain(context.root)
  end

  test "a NUL character in a capability does not stop the record", context do
    capability = TestTokens.capability(20_000)
    note = %{field: "note", op: "eq", value: "a\0b"}
    capabilities = [%{capability | caveats: [note | capability.caveats]}]

    token =
      TestTokens.sign(context.alice, context.bob,
        parent: context.root,
        capabilities: capabilities
      )

    assert {%{denial_reason: :caveat_field_missing}, [_, leaf]} = recorded_chain(token)
    assert [%{"caveats" => caveats}] = leaf["capabilities"]
    assert %{"field" => "note", "op" => "eq", "value" => "a\uFFFDb"} in caveats
  end
end
