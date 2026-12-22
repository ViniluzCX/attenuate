# Registers a user identity, so that the server can issue a root token to it.
# It can be run again safely: an identity that already exists is kept as it is.
#
#     mix run priv/repo/demo_identity.exs <did> <name>

alias Attenuate.Identities.Identity
alias Attenuate.Repo

case System.argv() do
  ["did:key:" <> _ = did, display_name] ->
    Repo.insert!(
      %Identity{did: did, display_name: display_name, identity_type: :user},
      on_conflict: :nothing,
      conflict_target: :did
    )

    IO.puts("Identity registered: #{display_name} (#{did})")

  _ ->
    Mix.raise("usage: mix run priv/repo/demo_identity.exs <did> <name>")
end
