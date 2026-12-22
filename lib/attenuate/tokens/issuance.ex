defmodule Attenuate.Tokens.Issuance do
  @moduledoc """
  The issuance of a root token going through the pipeline of
  `Attenuate.Tokens.IssueRootToken`. A step that fails fills
  `issuance_error`, and the following steps only work while it is `nil`.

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
    issuance_error: nil
  ]

  @spec refuse(t(), atom()) :: t()
  def refuse(issuance, issuance_error),
    do: %{issuance | issuance_error: issuance_error}

  @doc "Refuses for a failure of Postgres, which is logged."
  @spec store_unavailable(t(), Exception.t()) :: t()
  def store_unavailable(issuance, error) do
    Logger.error("root token not issued: #{Exception.message(error)}")
    refuse(issuance, :store_unavailable)
  end
end
