defmodule Attenuate.DelegationFixtures do
  @moduledoc "Issued root tokens and observed links, inserted directly."

  alias Attenuate.Identities.Identity
  alias Attenuate.Repo
  alias Attenuate.Tokens.{IssuedRootToken, ObservedDelegationLink}
  alias Attenuate.TestTokens

  def did, do: TestTokens.key().did

  def capability(caveats \\ [%{"field" => "amount_cents", "op" => "lte", "value" => 100}]),
    do: %{"with" => "pix://accounts/", "can" => "transfer", "caveats" => caveats}

  @doc "A root token from a registered issuer to a registered user."
  def root_token do
    [issuer, audience] =
      for {name, type} <- [{"Server issuer", :issuer}, {"Alice", :user}] do
        Repo.insert!(%Identity{did: did(), display_name: name, identity_type: type})
      end

    now = System.os_time(:second)

    token = %IssuedRootToken{
      jti: TestTokens.jti(),
      issuer_id: issuer.id,
      audience_id: audience.id,
      capabilities: [capability()],
      nbf: now - 60,
      exp: now + 3600
    }

    %{jti: Repo.insert!(token).jti, audience_did: audience.did}
  end

  @doc """
  A link below `parent`, signed by its audience. `attributes` replace any field.
  """
  def link(parent, attributes \\ []) do
    Repo.insert!(
      struct!(
        %ObservedDelegationLink{
          jti: TestTokens.jti(),
          parent_jti: parent.jti,
          issuer_did: parent.audience_did,
          audience_did: did(),
          capabilities: [capability()],
          exp: System.os_time(:second) + 1800,
          first_seen_at: DateTime.utc_now()
        },
        attributes
      )
    )
  end
end
