defmodule Attenuate.Authorization.ListAuthorizationDecisions do
  @moduledoc """
  A page of the recorded decisions. The params are a map with string keys, all
  optional: `"result"` (`"accepted"` or `"denied"`) and one cursor, the id in
  `"older_than"` or in `"newer_than"`. Values that are not valid are ignored.
  """

  alias Attenuate.Authorization.DecisionPage
  alias Attenuate.Authorization.Queries.AuthorizationDecisionsPage

  @page_size 25

  @spec call(map()) :: DecisionPage.t()
  def call(params) do
    params
    |> read_page_request()
    |> fetch_page()
  end

  defp read_page_request(params) do
    {direction, cursor} =
      read_cursor(Ecto.UUID.cast(params["older_than"]), Ecto.UUID.cast(params["newer_than"]))

    # One more than the page, to know whether there is a following one.
    %{
      result: read_result(params["result"]),
      direction: direction,
      cursor: cursor,
      limit: @page_size + 1
    }
  end

  defp read_cursor({:ok, older_than}, _newer_than), do: {:older, older_than}
  defp read_cursor(_older_than, {:ok, newer_than}), do: {:newer, newer_than}
  defp read_cursor(_older_than, _newer_than), do: {:older, nil}

  defp read_result("accepted"), do: :accepted
  defp read_result("denied"), do: :denied
  defp read_result(_other), do: nil

  defp fetch_page(page_request) do
    page_request
    |> AuthorizationDecisionsPage.call()
    |> build_page(page_request)
  end

  defp build_page(found, %{direction: :older, cursor: cursor}) do
    %DecisionPage{
      decisions: Enum.take(found, @page_size),
      has_newer?: cursor != nil,
      has_older?: length(found) > @page_size
    }
  end

  defp build_page(found, %{direction: :newer}) do
    %DecisionPage{
      decisions: found |> Enum.take(@page_size) |> Enum.reverse(),
      has_newer?: length(found) > @page_size,
      has_older?: true
    }
  end
end
