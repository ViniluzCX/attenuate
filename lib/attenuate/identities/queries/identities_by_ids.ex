defmodule Attenuate.Identities.Queries.IdentitiesByIds do
  @moduledoc "The identities with these ids."

  import Ecto.Query

  alias Attenuate.Identities.Identity
  alias Attenuate.Repo

  @spec call([Ecto.UUID.t()]) :: [Identity.t()]
  def call(ids), do: Repo.all(from identity in Identity, where: identity.id in ^ids)
end
