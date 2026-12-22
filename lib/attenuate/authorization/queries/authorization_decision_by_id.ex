defmodule Attenuate.Authorization.Queries.AuthorizationDecisionById do
  @moduledoc "One decision, or `nil` when there is none or `id` is not an id."

  alias Attenuate.Authorization.AuthorizationDecision
  alias Attenuate.Repo

  @spec call(String.t()) :: AuthorizationDecision.t() | nil
  def call(id) do
    id
    |> Ecto.UUID.cast()
    |> fetch_decision()
  end

  defp fetch_decision({:ok, id}), do: Repo.get(AuthorizationDecision, id)
  defp fetch_decision(:error), do: nil
end
