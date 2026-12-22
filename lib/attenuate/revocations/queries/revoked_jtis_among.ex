defmodule Attenuate.Revocations.Queries.RevokedJtisAmong do
  @moduledoc "The `jti`s of a list that are revoked in Postgres."

  import Ecto.Query

  alias Attenuate.Repo
  alias Attenuate.Revocations.RevokedTokenLink

  @spec call([String.t()]) :: [String.t()]
  def call(jtis),
    do: Repo.all(from link in RevokedTokenLink, where: link.jti in ^jtis, select: link.jti)
end
