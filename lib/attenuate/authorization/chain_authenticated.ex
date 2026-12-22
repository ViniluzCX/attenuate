defmodule Attenuate.Authorization.ChainAuthenticated do
  @moduledoc """
  Whether the chain of a decision passed authentication: signatures, trusted
  root and issuers. Only then do its `jti`s say which links were presented; a
  forged token can carry the `jti` of a real one.
  """

  alias Attenuate.Authorization.AuthorizationDecision

  # The reasons verification gives after authenticating the chain (section 9.2).
  @denials_after_authentication ~w(
    capability_widened caveat_removed caveat_widened exp_exceeds_parent nbf_before_parent
    token_not_yet_valid token_expired token_revoked
    capability_not_granted caveat_field_missing caveat_not_satisfied
  )

  @spec call(AuthorizationDecision.t()) :: boolean()
  def call(%AuthorizationDecision{authorization_result: :accepted}), do: true

  def call(%AuthorizationDecision{denial_reason: denial_reason})
      when denial_reason in @denials_after_authentication,
      do: true

  def call(%AuthorizationDecision{}), do: false
end
