defmodule Attenuate.Authorization.Request do
  @moduledoc """
  An authorization request going through the pipeline of
  `Attenuate.Authorization.AuthorizeRequest`. A step that fails marks it as
  `halted?` with the `denial_reason`.
  """

  @type t :: %__MODULE__{}

  defstruct [
    # Input.
    :token,
    :requested_resource,
    :requested_action,
    :request_context,
    # The server's clock, never given by the client.
    :verification_time,
    :chain_hash,
    # Loaded. `nil` issuers mean they could not be read.
    trusted_root_issuers: [],
    # From the root to the leaf. Not trusted before verify_chain: they are only
    # used to look up revocation.
    chain_jtis: [],
    revoked_jtis: [],
    # Result.
    leaf_jti: nil,
    authorization_result: nil,
    denial_reason: nil,
    failed_link_index: nil,
    granted_capability: nil,
    halted?: false
  ]

  @doc "Denies the request and stops the pipeline."
  @spec halt(t(), atom()) :: t()
  def halt(request, denial_reason) do
    %{request | authorization_result: :denied, denial_reason: denial_reason, halted?: true}
  end
end
