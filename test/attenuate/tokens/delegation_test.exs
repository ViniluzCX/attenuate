defmodule Attenuate.Tokens.DelegationTest do
  use Attenuate.DataCase, async: false

  import Attenuate.DelegationFixtures

  alias Attenuate.{Revocations, TestTokens, Tokens}
  alias Attenuate.Identities.Identity

  @moduletag :capture_log
  # A walk that does not end fails instead of hanging.
  @moduletag timeout: 10_000

  defp jtis(%{nodes: nodes}), do: Enum.map(nodes, & &1.jti)

  test "the chain goes from the root to the leaf" do
    root = root_token()
    middle = link(root)
    leaf = link(middle)
    _sibling = link(root)

    chain = Tokens.delegation_chain(leaf.jti)

    assert jtis(chain) == [root.jti, middle.jti, leaf.jti]
    assert chain.complete?
    assert [%{issuer_name: "Server issuer", audience_name: "Alice"} | _] = chain.nodes
  end

  test "the tree holds every branch, parents first" do
    root = root_token()
    middle = link(root)
    leaf = link(middle)
    sibling = link(root)

    tree = Tokens.delegation_tree(root.jti)

    assert jtis(tree) == [root.jti, middle.jti, sibling.jti, leaf.jti]
    refute tree.truncated?
  end

  test "an unknown root has no tree and an unknown leaf no chain" do
    assert Tokens.delegation_tree(TestTokens.jti()) == nil
    assert Tokens.delegation_tree("a" <> <<0>>) == nil
    assert %{nodes: [], complete?: false} = Tokens.delegation_chain(TestTokens.jti())
  end

  test "a link that points to itself does not loop" do
    did = did()
    jti = TestTokens.jti()
    link(%{jti: jti, audience_did: did}, jti: jti, audience_did: did)

    assert %{complete?: false} = chain = Tokens.delegation_chain(jti)
    assert jtis(chain) == [jti]
  end

  test "a cycle does not loop on the way up" do
    did = did()
    [first, second] = [TestTokens.jti(), TestTokens.jti()]
    link(%{jti: second, audience_did: did}, jti: first, audience_did: did)
    link(%{jti: first, audience_did: did}, jti: second, audience_did: did)

    chain = Tokens.delegation_chain(first)

    assert jtis(chain) == [second, first]
    refute chain.complete?
  end

  # The only way back into a tree is a link with the `jti` of its root.
  test "a cycle through the root does not loop on the way down" do
    root = root_token()
    child = link(root, audience_did: root.audience_did)
    link(child, jti: root.jti, audience_did: root.audience_did)

    assert jtis(Tokens.delegation_tree(root.jti)) == [root.jti, child.jti]
  end

  test "a root that points to itself does not loop" do
    root = root_token()
    link(root, jti: root.jti, audience_did: root.audience_did)

    assert jtis(Tokens.delegation_tree(root.jti)) == [root.jti]
  end

  test "a link only hangs below the audience that could delegate it" do
    root = root_token()
    grafted = link(root, issuer_did: did())

    assert jtis(Tokens.delegation_tree(root.jti)) == [root.jti]

    chain = Tokens.delegation_chain(grafted.jti)
    assert jtis(chain) == [grafted.jti]
    refute chain.complete?
  end

  test "stops at the depth of the spec" do
    root = root_token()
    links = Enum.scan(1..5, root, fn _, parent -> link(parent) end)
    [fourth, fifth] = Enum.take(links, -2)

    assert length(Tokens.delegation_tree(root.jti).nodes) == 5
    assert Tokens.delegation_chain(fourth.jti).complete?
    refute Tokens.delegation_chain(fifth.jti).complete?
  end

  test "shows at most 500 links" do
    root = root_token()
    for _ <- 1..499, do: link(root)

    assert %{truncated?: false} = tree = Tokens.delegation_tree(root.jti)
    assert length(tree.nodes) == 500

    link(root)

    assert %{truncated?: true} = tree = Tokens.delegation_tree(root.jti)
    assert length(tree.nodes) == 500
  end

  test "marks the revoked link and the ones below it" do
    root = root_token()
    middle = link(root)
    leaf = link(middle)
    sibling = link(root)
    [identity | _] = Repo.all(Identity)

    {:ok, _} =
      Revocations.revoke_link(middle.jti, identity.id, "leak", System.os_time(:second) + 60)

    revocations = Map.new(Tokens.delegation_tree(root.jti).nodes, &{&1.jti, &1.revocation})

    assert revocations == %{
             root.jti => :not_revoked,
             middle.jti => :revoked,
             leaf.jti => :revoked_by_ancestor,
             sibling.jti => :not_revoked
           }
  end
end
