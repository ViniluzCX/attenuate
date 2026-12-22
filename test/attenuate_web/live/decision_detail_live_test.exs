defmodule AttenuateWeb.DecisionDetailLiveTest do
  use AttenuateWeb.ConnCase, async: false

  import Attenuate.DecisionFixtures
  import Phoenix.LiveViewTest

  setup %{conn: conn} do
    %{conn: with_dashboard_credentials(conn)}
  end

  test "shows why a decision was denied and at which link", %{conn: conn} do
    denied = denied_decision()

    {:ok, view, html} = live(conn, ~p"/dashboard/decisions/#{denied.id}")

    assert has_element?(view, "#denial", "Caveat not satisfied")
    assert has_element?(view, "#denial", "Link 1 (delegated)")
    assert has_element?(view, "#request-context", "amount_cents")
    assert html =~ denied.leaf_jti
    assert html =~ denied.chain_hash
  end

  test "names the root link and a denial without a link", %{conn: conn} do
    at_root = denied_decision(failed_link_index: 0)
    nowhere = denied_decision(failed_link_index: nil, leaf_jti: nil)

    {:ok, view, _html} = live(conn, ~p"/dashboard/decisions/#{at_root.id}")
    assert has_element?(view, "#denial", "Link 0 (root)")

    {:ok, view, _html} = live(conn, ~p"/dashboard/decisions/#{nowhere.id}")
    assert has_element?(view, "#denial", "No specific link")
  end

  test "an accepted decision has no denial", %{conn: conn} do
    {:ok, view, html} = live(conn, ~p"/dashboard/decisions/#{decision().id}")

    assert html =~ "Accepted decision"
    refute has_element?(view, "#denial")
  end

  test "an unknown or invalid id is not found", %{conn: conn} do
    for id <- [Ecto.UUID.generate(), "not-an-id"] do
      {:ok, _view, html} = live(conn, ~p"/dashboard/decisions/#{id}")

      assert html =~ "Decision not found"
    end
  end
end
