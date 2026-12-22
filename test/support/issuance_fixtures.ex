defmodule Attenuate.IssuanceFixtures do
  @moduledoc "The server's issuer, registered, and an audience for its root tokens."

  alias Attenuate.Identities.Identity
  alias Attenuate.{Native, Repo, TestTokens}

  def registered do
    {:ok, issuer_did} =
      Native.signing_key_did(Application.fetch_env!(:attenuate, :issuer_signing_seed))

    issuer = register(issuer_did, :issuer)
    alice = TestTokens.key()
    audience = register(alice.did, :user)

    %{issuer: issuer, alice: alice, audience: audience}
  end

  def register(did, identity_type),
    do: Repo.insert!(%Identity{did: did, display_name: "Test", identity_type: identity_type})

  def issuance_params(audience_did, overrides \\ %{}) do
    Map.merge(
      %{
        "audience_did" => audience_did,
        "capabilities" => [capability()],
        "expires_at" => System.os_time(:second) + 3600
      },
      overrides
    )
  end

  def capability do
    %{
      "with" => "pix://accounts/123",
      "can" => "transfer",
      "caveats" => [%{"field" => "amount_cents", "op" => "lte", "value" => 100_000}]
    }
  end

  def revocation_params(jti, revoker_did, overrides \\ %{}) do
    Map.merge(
      %{
        "jti" => jti,
        "revoked_by_did" => revoker_did,
        "revocation_reason" => "device lost",
        "expires_at" => System.os_time(:second) + 3600
      },
      overrides
    )
  end
end
