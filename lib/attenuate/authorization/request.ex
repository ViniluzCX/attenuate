defmodule Attenuate.Authorization.Request do
  @moduledoc """
  An authorization request going through the pipeline of
  `Attenuate.Authorization.AuthorizeRequest`. A step that fails fills
  `denial_reason`, and the following steps only work while it is `nil`.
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
    # The links below the root of an authentic chain, filled by verify_chain.
    verified_delegation_links: [],
    # What the decision records of an authentic chain, filled by
    # collect_verified_chain. `nil` when the chain was not authenticated.
    verified_chain: nil,
    # Result.
    leaf_jti: nil,
    authorization_result: nil,
    denial_reason: nil,
    failed_link_index: nil,
    granted_capability: nil
  ]

  @doc "Denies the request."
  @spec deny(t(), atom()) :: t()
  def deny(request, denial_reason) do
    %{request | authorization_result: :denied, denial_reason: denial_reason}
  end
end
