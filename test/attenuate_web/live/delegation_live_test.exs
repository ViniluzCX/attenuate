defmodule AttenuateWeb.DelegationLiveTest do
  use AttenuateWeb.ConnCase, async: false

  import Attenuate.DecisionFixtures
  import Attenuate.DelegationFixtures
  import Phoenix.LiveViewTest

  setup %{conn: conn} do
    root = root_token()
    middle = link(root)
    leaf = link(middle)

    %{conn: with_dashboard_credentials(conn), root: root, middle: middle, leaf: leaf}
  end

  test "shows the chain of a decision and marks the failed link", context do
    denied = denied_decision(leaf_jti: context.leaf.jti, failed_link_index: 1)

    {:ok, view, _html} = live(context.conn, ~p"/dashboard/decisions/#{denied.id}")

    assert has_element?(view, "#link-#{context.root.jti}", "Server issuer")
    assert has_element?(view, "#link-#{context.middle.jti}.failed", "amount_cents")
    refute has_element?(view, "#link-#{context.leaf.jti}.failed")
    assert has_element?(view, ~s(#full-tree[href="/dashboard/root-tokens/#{context.root.jti}"]))
  end

  test "hides the chain of a token that was not authenticated", context do
    forged =
      denied_decision(
        leaf_jti: context.leaf.jti,
        denial_reason: "invalid_signature",
        failed_link_index: 2
      )

    {:ok, view, _html} = live(context.conn, ~p"/dashboard/decisions/#{forged.id}")

    assert has_element?(view, "#chain-not-verified")
    refute has_element?(view, "#link-#{context.leaf.jti}")
  end

  test "does not mark a link of an incomplete chain", context do
    orphan = link(%{jti: "BBBBBBBBBBBBBBBBBBBBBB", audience_did: did()})
    denied = denied_decision(leaf_jti: orphan.jti, failed_link_index: 0)

    {:ok, view, _html} = live(context.conn, ~p"/dashboard/decisions/#{denied.id}")

    assert has_element?(view, "#chain-incomplete")
    refute has_element?(view, ".link.failed")
  end

  test "draws the tree of a root token", context do
    {:ok, view, html} = live(context.conn, ~p"/dashboard/root-tokens/#{context.root.jti}")

    assert html =~ "Delegation tree"

    nested =
      "#branch-#{context.root.jti} #branch-#{context.middle.jti} #branch-#{context.leaf.jti}"

    assert has_element?(view, nested)
  end

  test "an unknown root token is not found", %{conn: conn} do
    {:ok, _view, html} = live(conn, ~p"/dashboard/root-tokens/unknown")

    assert html =~ "Root token not found"
  end

  test "what comes from a token is escaped", context do
    script = "<script>alert(1)</script>"
    caveat = %{"field" => script, "op" => "eq", "value" => script}

    hostile =
      link(context.root,
        capabilities: [%{"with" => script, "can" => script, "caveats" => [caveat]}]
      )

    {:ok, view, html} = live(context.conn, ~p"/dashboard/root-tokens/#{context.root.jti}")

    for page <- [html, render(view)] do
      refute page =~ "<script>alert"
      assert page =~ "&lt;script&gt;alert(1)&lt;/script&gt;"
    end

    refute has_element?(view, "#link-#{hostile.jti} script")
  end

  test "a long value is cut, with the whole of it behind", context do
    long = String.duplicate("a", 120) <> "THE-END"
    caveat = %{"field" => "note", "op" => "eq", "value" => long}
    node = link(context.root, capabilities: [capability([caveat])])

    {:ok, view, _html} = live(context.conn, ~p"/dashboard/root-tokens/#{context.root.jti}")

    card = "#link-#{node.jti} details.long-value"
    assert has_element?(view, card <> " summary", "…")
    refute has_element?(view, card <> " summary", "THE-END")
    assert has_element?(view, card <> " > span", "THE-END")
  end

  test "a time no calendar holds is shown as it is", context do
    link(context.root, exp: 9_007_199_254_740_991)

    {:ok, _view, html} = live(context.conn, ~p"/dashboard/root-tokens/#{context.root.jti}")

    assert html =~ "9007199254740991"
  end

  test "the tree asks for the credentials", context do
    conn = get(build_conn(), ~p"/dashboard/root-tokens/#{context.root.jti}")

    assert conn.status == 401
  end
end
