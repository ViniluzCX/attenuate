defmodule Attenuate.Revocations.Revocation do
  @moduledoc """
  A revocation going through the pipeline of `Attenuate.Revocations.Revoke`. A
  step that fails fills `revocation_error`, and the following steps only work
  while it is `nil`.
  """

  require Logger

  @type t :: %__MODULE__{}

  defstruct [
    # Input.
    :jti,
    :revoked_by_did,
    :revocation_reason,
    # The `exp` of the link, in Unix seconds. Only sets the life of the cache.
    :expires_at,
    # Loaded.
    :revoked_by_identity_id,
    # Result.
    revoked_link: nil,
    already_revoked?: false,
    revocation_error: nil
  ]

  @spec refuse(t(), atom()) :: t()
  def refuse(revocation, revocation_error),
    do: %{revocation | revocation_error: revocation_error}

  @doc "Refuses for a failure of Postgres, which is logged."
  @spec store_unavailable(t(), Exception.t()) :: t()
  def store_unavailable(revocation, error) do
    Logger.error("revocation not recorded: #{Exception.message(error)}")
    refuse(revocation, :store_unavailable)
  end
end
