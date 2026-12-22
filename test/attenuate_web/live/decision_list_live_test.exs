defmodule AttenuateWeb.DecisionListLiveTest do
  # Not async: decisions are announced to every subscriber.
  use AttenuateWeb.ConnCase, async: false

  import Attenuate.DecisionFixtures
  import Phoenix.LiveViewTest

  alias Attenuate.Authorization.DecisionBroadcast

  setup %{conn: conn} do
    %{conn: with_dashboard_credentials(conn)}
  end

  defp row(decision), do: "#decision-#{decision.id}"

  test "lists the decisions", %{conn: conn} do
    accepted = decision()
    denied = denied_decision()

    {:ok, view, html} = live(conn, ~p"/dashboard/decisions")

    assert html =~ "Authorization decisions"
    assert has_element?(view, row(accepted), "Accepted")
    assert has_element?(view, row(denied), "Caveat not satisfied")
  end

  test "says when there is nothing to show", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/dashboard/decisions")

    assert has_element?(view, "#no-decisions")
  end

  test "filters by result", %{conn: conn} do
    accepted = decision()
    denied = denied_decision()
    {:ok, view, _html} = live(conn, ~p"/dashboard/decisions")

    view |> element("#filter-denied") |> render_click()

    assert_patch(view, ~p"/dashboard/decisions?result=denied")
    assert has_element?(view, row(denied))
    refute has_element?(view, row(accepted))
  end

  test "moves between pages", %{conn: conn} do
    [oldest | _] = recorded = decisions(26)
    newest = List.last(recorded)
    {:ok, view, _html} = live(conn, ~p"/dashboard/decisions")
    refute has_element?(view, row(oldest))

    view |> element("#older") |> render_click()
    assert has_element?(view, row(oldest))
    refute has_element?(view, row(newest))

    view |> element("#newer") |> render_click()
    assert_patch(view, ~p"/dashboard/decisions")
    assert has_element?(view, row(newest))
  end

  test "shows a new decision as it is recorded", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/dashboard/decisions")

    first = decision()
    DecisionBroadcast.announce()
    assert has_element?(view, row(first))

    # Within the cooldown: shown when it is over.
    second = decision()
    DecisionBroadcast.announce()
    Process.sleep(150)
    assert has_element?(view, row(second))
  end

  test "another page only says that there are new decisions", %{conn: conn} do
    cursor = decision()
    {:ok, view, _html} = live(conn, ~p"/dashboard/decisions?older_than=#{cursor.id}")

    new = decision()
    DecisionBroadcast.announce()

    assert has_element?(view, "#new-decisions")
    refute has_element?(view, row(new))
  end
end
