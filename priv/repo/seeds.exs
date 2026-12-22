# Script for populating the database. It can be run again safely:
#
#     mix run priv/repo/seeds.exs

alias Attenuate.Identities.Identity
alias Attenuate.{Native, Repo}

# Registers the issuer whose private key is ISSUER_SIGNING_SEED.
{:ok, issuer_did} =
  Native.signing_key_did(Application.fetch_env!(:attenuate, :issuer_signing_seed))

Repo.insert!(
  %Identity{did: issuer_did, display_name: "Server issuer", identity_type: :issuer},
  on_conflict: :nothing,
  conflict_target: :did
)

IO.puts("Issuer registered: #{issuer_did}")
