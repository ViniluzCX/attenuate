defmodule Attenuate.Identities.Queries.IdentityByDid do
  @moduledoc "The identity with a given DID."

  alias Attenuate.Identities.Identity
  alias Attenuate.Repo

  @spec call(String.t()) :: Identity.t() | nil
  def call(did), do: Repo.get_by(Identity, did: did)
end
