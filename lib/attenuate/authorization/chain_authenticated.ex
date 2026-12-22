defmodule Attenuate.Authorization.ChainAuthenticated do
  @moduledoc """
  Whether the chain of a decision, or of a request being decided, passed
  authentication: signatures, trusted
  root and issuers. Only then do its `jti`s say which links were presented; a
  forged token can carry the `jti` of a real one.
  """

  alias Attenuate.Authorization.{AuthorizationDecision, Request}

  # The reasons verification gives after authenticating the chain (section 9.2),
  # as a request holds them and as they are recorded.
  @denials_after_authentication ~w(
    capability_widened caveat_removed caveat_widened exp_exceeds_parent nbf_before_parent
    token_not_yet_valid token_expired token_revoked
    capability_not_granted caveat_field_missing caveat_not_satisfied
  )a

  @denial_reasons_after_authentication @denials_after_authentication ++
                                         Enum.map(@denials_after_authentication, &to_string/1)

  @spec call(AuthorizationDecision.t() | Request.t()) :: boolean()
  def call(%{authorization_result: :accepted}), do: true

  def call(%{denial_reason: denial_reason})
      when denial_reason in @denial_reasons_after_authentication,
      do: true

  def call(_undecided_or_unauthenticated), do: false
end
