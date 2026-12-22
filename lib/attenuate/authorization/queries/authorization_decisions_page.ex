defmodule Attenuate.Authorization.Queries.AuthorizationDecisionsPage do
  @moduledoc """
  Decisions next to a cursor. Ids are ULIDs, so their order is the order in
  which the decisions were recorded.

  `:older` gives the decisions before the cursor, newest first, and `:newer` the
  ones after it, oldest first. A `nil` cursor starts at the newest decision and
  a `nil` result takes both results.
  """

  import Ecto.Query

  alias Attenuate.Authorization.AuthorizationDecision
  alias Attenuate.Repo

  @type page_request :: %{
          result: :accepted | :denied | nil,
          direction: :older | :newer,
          cursor: Ecto.UUID.t() | nil,
          limit: pos_integer()
        }

  @spec call(page_request()) :: [AuthorizationDecision.t()]
  def call(page_request), do: Repo.all(page_query(page_request))

  defp page_query(page_request) do
    AuthorizationDecision
    |> filter_by_result(page_request.result)
    |> start_at_cursor(page_request.direction, page_request.cursor)
    |> limit(^page_request.limit)
  end

  defp filter_by_result(query, nil), do: query
  defp filter_by_result(query, result), do: where(query, authorization_result: ^result)

  defp start_at_cursor(query, :older, nil), do: order_by(query, desc: :id)

  defp start_at_cursor(query, :older, cursor),
    do: query |> where([decision], decision.id < ^cursor) |> order_by(desc: :id)

  defp start_at_cursor(query, :newer, cursor),
    do: query |> where([decision], decision.id > ^cursor) |> order_by(asc: :id)
end
