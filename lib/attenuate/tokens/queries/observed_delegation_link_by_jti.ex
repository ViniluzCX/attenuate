defmodule Attenuate.Tokens.Queries.ObservedDelegationLinkByJti do
  @moduledoc "One observed link."

  alias Attenuate.Repo
  alias Attenuate.Tokens.ObservedDelegationLink

  @spec call(String.t()) :: ObservedDelegationLink.t() | nil
  def call(jti), do: Repo.get(ObservedDelegationLink, jti)
end
