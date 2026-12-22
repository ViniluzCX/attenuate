defmodule Attenuate.Identities.Queries.TrustedRootIssuer do
  @moduledoc "The trusted root issuer with a given DID."

  import Ecto.Query

  alias Attenuate.Identities.Identity
  alias Attenuate.Identities.Queries.TrustedRootIssuers
  alias Attenuate.Repo

  @spec call(String.t()) :: Identity.t() | nil
  def call(did) do
    TrustedRootIssuers.call()
    |> where([identity], identity.did == ^did)
    |> Repo.one()
  end
end
