defmodule Attenuate.Revocations.Queries.RevokedTokenLinkByJti do
  @moduledoc "The record of a revoked link. Raises when the link is not revoked."

  alias Attenuate.Repo
  alias Attenuate.Revocations.RevokedTokenLink

  @spec call(String.t()) :: RevokedTokenLink.t()
  def call(jti), do: Repo.get!(RevokedTokenLink, jti)
end
