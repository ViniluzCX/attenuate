defmodule Attenuate.Authorization.ListAuthorizationDecisionsTest do
  use Attenuate.DataCase, async: true

  import Attenuate.DecisionFixtures

  alias Attenuate.Authorization

  defp ids(page), do: Enum.map(page.decisions, & &1.id)

  test "pages from the newest decision to the oldest and back" do
    newest_first = 30 |> decisions() |> Enum.reverse() |> Enum.map(& &1.id)

    first = Authorization.list_decisions(%{})
    assert ids(first) == Enum.take(newest_first, 25)
    assert %{has_newer?: false, has_older?: true} = first

    second = Authorization.list_decisions(%{"older_than" => List.last(ids(first))})
    assert ids(second) == Enum.drop(newest_first, 25)
    assert %{has_newer?: true, has_older?: false} = second

    back = Authorization.list_decisions(%{"newer_than" => hd(ids(second))})
    assert ids(back) == ids(first)
    assert %{has_newer?: false, has_older?: true} = back
  end

  test "filters by result" do
    accepted = decision()
    denied = denied_decision()

    assert ids(Authorization.list_decisions(%{"result" => "accepted"})) == [accepted.id]
    assert ids(Authorization.list_decisions(%{"result" => "denied"})) == [denied.id]
  end

  test "ignores params that are not valid" do
    recorded = decision()
    params = %{"result" => "other", "older_than" => "x", "newer_than" => ["y"]}

    assert ids(Authorization.list_decisions(params)) == [recorded.id]
  end

  test "a decision that does not exist is nil" do
    assert Authorization.decision("not an id") == nil
    assert Authorization.decision(Ecto.UUID.generate()) == nil
  end
end
