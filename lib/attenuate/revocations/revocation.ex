defmodule Attenuate.Revocations.Revocation do
  @moduledoc """
  A revocation going through the pipeline of `Attenuate.Revocations.revoke/1`. A
  step that fails marks it as `halted?` with the `revocation_error`.
  """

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
end
