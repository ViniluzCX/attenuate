defmodule Attenuate.Tokens.Queries.IssuedRootTokenByJti do
  @moduledoc "The record of the root token with a given `jti`."

  alias Attenuate.Repo
  alias Attenuate.Tokens.IssuedRootToken

  @spec call(String.t()) :: IssuedRootToken.t() | nil
  def call(jti), do: Repo.get(IssuedRootToken, jti)
end
