defmodule Attenuate.Identities.Queries.TrustedRootIssuerDids do
  @moduledoc "The DIDs of the trusted root issuers."

  import Ecto.Query

  alias Attenuate.Identities.Queries.TrustedRootIssuers
  alias Attenuate.Repo

  @spec call() :: [String.t()]
  def call do
    TrustedRootIssuers.call()
    |> select([identity], identity.did)
    |> Repo.all()
  end
end
