defmodule Attenuate.Tokens.IssueRootToken do
  @moduledoc "The pipeline that signs a root token and records it."

  alias Attenuate.Tokens.Issuance
  alias Attenuate.Tokens.Steps

  @spec call(map()) :: Issuance.t()
  def call(params) do
    params
    |> Steps.BuildIssuance.call()
    |> Steps.LoadIssuer.call()
    |> Steps.LoadAudience.call()
    |> Steps.SignToken.call()
    |> Steps.RecordToken.call()
  end
end
