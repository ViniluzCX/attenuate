defmodule AttenuateWeb.DecisionLabels do
  @moduledoc """
  How the fields of a decision read on screen. Each message is written out, so
  that `mix gettext.extract` finds it.
  """

  use AttenuateWeb, :html

  def result_label(:accepted), do: dgettext("dashboard", "Accepted")
  def result_label(:denied), do: dgettext("dashboard", "Denied")

  def denial_reason_label("malformed_token"), do: dgettext("dashboard", "Malformed token")
  def denial_reason_label("unknown_operator"), do: dgettext("dashboard", "Unknown operator")
  def denial_reason_label("malformed_caveat"), do: dgettext("dashboard", "Malformed caveat")
  def denial_reason_label("chain_too_deep"), do: dgettext("dashboard", "Chain too deep")
  def denial_reason_label("invalid_header"), do: dgettext("dashboard", "Invalid header")
  def denial_reason_label("invalid_signature"), do: dgettext("dashboard", "Invalid signature")

  def denial_reason_label("untrusted_root_issuer"),
    do: dgettext("dashboard", "Untrusted root issuer")

  def denial_reason_label("issuer_audience_mismatch"),
    do: dgettext("dashboard", "Issuer is not the parent's audience")

  def denial_reason_label("capability_widened"), do: dgettext("dashboard", "Capability widened")
  def denial_reason_label("caveat_removed"), do: dgettext("dashboard", "Caveat removed")
  def denial_reason_label("caveat_widened"), do: dgettext("dashboard", "Caveat widened")

  def denial_reason_label("exp_exceeds_parent"),
    do: dgettext("dashboard", "Expires after its parent")

  def denial_reason_label("nbf_before_parent"),
    do: dgettext("dashboard", "Valid before its parent")

  def denial_reason_label("token_not_yet_valid"),
    do: dgettext("dashboard", "Token not yet valid")

  def denial_reason_label("token_expired"), do: dgettext("dashboard", "Token expired")
  def denial_reason_label("token_revoked"), do: dgettext("dashboard", "Token revoked")

  def denial_reason_label("capability_not_granted"),
    do: dgettext("dashboard", "Capability not granted")

  def denial_reason_label("caveat_field_missing"),
    do: dgettext("dashboard", "Caveat field missing")

  def denial_reason_label("caveat_not_satisfied"),
    do: dgettext("dashboard", "Caveat not satisfied")

  def denial_reason_label("revocation_store_unavailable"),
    do: dgettext("dashboard", "Revocation store unavailable")

  def denial_reason_label("trusted_issuers_unavailable"),
    do: dgettext("dashboard", "Trusted issuers unavailable")

  def denial_reason_label("audit_unavailable"), do: dgettext("dashboard", "Audit unavailable")

  def denial_reason_label("verification_failed"),
    do: dgettext("dashboard", "Verification failed")

  # A reason added later still shows, by its name in the database.
  def denial_reason_label(denial_reason), do: denial_reason

  def failed_link_label(nil), do: dgettext("dashboard", "No specific link")
  def failed_link_label(0), do: dgettext("dashboard", "Link %{index} (root)", index: 0)

  def failed_link_label(index),
    do: dgettext("dashboard", "Link %{index} (delegated)", index: index)

  def recorded_at(%DateTime{} = inserted_at),
    do: Calendar.strftime(inserted_at, "%Y-%m-%d %H:%M:%S")
end
