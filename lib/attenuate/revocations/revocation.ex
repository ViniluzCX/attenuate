defmodule Attenuate.Revocations.Revocation do
  @moduledoc """
  A revocation going through the pipeline of `Attenuate.Revocations.Revoke`. A
  step that fails marks it as `halted?` with the `revocation_error`.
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
    revocation_error: nil,
    halted?: false
  ]

  @spec halt(t(), atom()) :: t()
  def halt(revocation, revocation_error),
    do: %{revocation | revocation_error: revocation_error, halted?: true}

  @doc "Halts for a failure of Postgres, which is logged."
  @spec store_unavailable(t(), Exception.t()) :: t()
  def store_unavailable(revocation, error) do
    Logger.error("revocation not recorded: #{Exception.message(error)}")
    halt(revocation, :store_unavailable)
  end
end
