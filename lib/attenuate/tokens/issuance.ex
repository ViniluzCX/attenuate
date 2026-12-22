defmodule Attenuate.Tokens.Issuance do
  @moduledoc """
  The issuance of a root token going through the pipeline of
  `Attenuate.Tokens.IssueRootToken`. A step that fails marks it as `halted?` with
  the `issuance_error`.

  The signing key is never held here, so that it is never printed with it.
  """

  require Logger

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

  @spec halt(t(), atom()) :: t()
  def halt(issuance, issuance_error),
    do: %{issuance | issuance_error: issuance_error, halted?: true}

  @doc "Halts for a failure of Postgres, which is logged."
  @spec store_unavailable(t(), Exception.t()) :: t()
  def store_unavailable(issuance, error) do
    Logger.error("root token not issued: #{Exception.message(error)}")
    halt(issuance, :store_unavailable)
  end
end
