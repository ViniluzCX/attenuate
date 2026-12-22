defmodule Attenuate.Identities.Queries.IdentitiesByDids do
  @moduledoc "The registered identities among these DIDs."

  import Ecto.Query

  alias Attenuate.Identities.Identity
  alias Attenuate.Repo

  @spec call([String.t()]) :: [Identity.t()]
  def call(dids), do: Repo.all(from identity in Identity, where: identity.did in ^dids)
end
