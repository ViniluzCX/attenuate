defmodule Attenuate.Tokens.Issuance do
  @moduledoc """
  The issuance of a root token going through the pipeline of `Attenuate.Tokens`. A
  step that fails marks it as `halted?` with the `issuance_error`.

  The signing key is never held here, so that it is never printed with it.
  """

  @type t :: %__MODULE__{}

  defstruct [
    # Input. Times are in Unix seconds.
    :audience_did,
    :capabilities,
    :not_before,
    :expires_at,
    # Loaded.
    :issuer,
    :audience,
    # Result.
    token: nil,
    jti: nil,
    issuance_error: nil,
    halted?: false
  ]
end
