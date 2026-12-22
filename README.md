# attenuate

[![CI](https://github.com/ViniluzCX/attenuate/actions/workflows/ci.yml/badge.svg)](https://github.com/ViniluzCX/attenuate/actions/workflows/ci.yml)

Capability tokens that can be delegated offline with ever narrower permissions, and a server that verifies the whole delegation chain, link by link. Written in Elixir and Rust.

## The problem

Sharing part of an access usually means one of two things. Either you go through the server every time, which makes each delegation depend on it, or you hand over your own credential, which gives the other party everything you can do, with no limit on amount, time or destination.

## The idea

Permissions work like a chain of powers of attorney:

1. The server issues a **root token** with some permissions.
2. Its holder creates a **derived token** with fewer of them (a lower amount, a shorter life, a fixed recipient), on their own machine, without calling the server.
3. Each link is signed by whoever delegated and carries the previous one inside it.
4. When the token is used, the server checks the chain link by link: signatures, who delegated to whom, that no link widened its parent, validity and revocation. Then it checks the request against the last link.

For example, you may transfer up to R$ 1,000. To let an assistant pay one bill, you derive a token that only allows up to R$ 200, to that recipient, for one hour. If that token leaks, that is the most that can be lost.

The central property is that **no attenuation ever widens permissions**. Any failure denies the request with a reason and the index of the link that failed, and every decision is recorded. Revoking a link also brings down everything delegated from it.

The format is a compact JWS signed with Ed25519, inspired by [UCAN](https://ucan.xyz/). The verifier is implemented from scratch.

## Architecture

```mermaid
flowchart LR
    client([Client])
    admin([Admin])
    delegator([Delegator, offline])

    cli["CLI<br/>cli/"]

    subgraph server [Phoenix server]
        web["API and dashboard<br/>lib/attenuate_web/"]
        context["Contexts and pipeline<br/>lib/attenuate/"]
        nif["NIF<br/>native/attenuate_nif/"]
    end

    core["attenuate_core<br/>crates/attenuate_core/"]
    postgres[(PostgreSQL)]
    redis[(Redis)]

    delegator --> cli
    client -- token and request --> web
    admin -- issue and revoke --> web
    web --> context
    context --> nif
    context --> postgres
    context --> redis
    cli --> core
    nif --> core
```

| Part | Where | What it does |
| --- | --- | --- |
| `attenuate_core` | [`crates/attenuate_core/`](crates/attenuate_core/) (Rust) | Strict parsing, chain verification and attenuation |
| NIF | [`native/attenuate_nif/`](native/attenuate_nif/) (Rust, Rustler) | Thin layer that exposes the crate to Elixir |
| CLI | [`cli/`](cli/) (Rust) | `keygen`, `inspect`, `delegate` and `verify`, all offline |
| Contexts and pipeline | [`lib/attenuate/`](lib/attenuate/) (Elixir) | Loads trusted issuers and revocations, calls the NIF, records the decision |
| Web | [`lib/attenuate_web/`](lib/attenuate_web/) (Phoenix) | API and LiveView dashboard |

The CLI and the server share the same verification code. The verification itself is a pure function: it receives the token, the request, the trusted issuers, the revoked ids and the time, and never touches the database or the cache. PostgreSQL is the source of truth; Redis caches revocations.

## Running locally

### Requirements

- Elixir 1.20 and Erlang/OTP 28
- Rust 1.91 or newer
- Docker with Docker Compose
- `curl`, `jq` and `openssl`, used by the commands below

CI runs Elixir 1.20, OTP 28 and the latest stable Rust.

### Setup

Copy the example environment file:

```sh
cp .env.example .env
```

Fill in the empty variables in `.env`. The file explains each one, and these commands generate suitable values:

| Variable | Value |
| --- | --- |
| `SECRET_KEY_BASE` | `openssl rand -base64 48` |
| `ISSUER_SIGNING_SEED` | `openssl rand -hex 32` |
| `ADMIN_API_KEY` | `openssl rand -hex 32` |
| `DASHBOARD_USERNAME` | a user name of your choice, without `:` |
| `DASHBOARD_PASSWORD` | `openssl rand -hex 32` |

Then start PostgreSQL and Redis, prepare the database and run the server:

```sh
docker compose up -d
mix setup
mix phx.server
```

The server listens on `http://localhost:4000`.

## Demo

The server issues a token to Alice, Alice delegates to Bob, Bob delegates to Carol, and then the link between Alice and Bob is revoked.

```text
server ──root──▶ Alice ──▶ Bob ──▶ Carol
  up to 100000   up to 20000,     up to 15000
                 recipient-42
```

Amounts are integers in the smallest unit of the currency (cents).

Keep the server running and use a second terminal, at the root of the repository. All the steps must run in that same terminal, because they share shell variables. In the outputs, tokens and `did:key`s are replaced by placeholders; ids and timestamps will differ on your machine.

### 1. Create the keys

Build the CLI and create one key for each participant. `keygen` writes the private key to a file and prints the public `did:key`.

```sh
cargo build --release -p attenuate_cli
export PATH="$PWD/target/release:$PATH"
DEMO=$(mktemp -d)

ALICE=$(attenuate keygen --out "$DEMO/alice.key")
BOB=$(attenuate keygen --out "$DEMO/bob.key")
CAROL=$(attenuate keygen --out "$DEMO/carol.key")
```

### 2. Register Alice

The server only issues root tokens to identities it knows. Bob and Carol do not need to be registered: delegation happens without the server.

```sh
mix run priv/repo/demo_identity.exs "$ALICE" Alice
```

```text
Identity registered: Alice (<ALICE_DID>)
```

(Query logs omitted.)

### 3. Issue the root token

Replace `<ADMIN_API_KEY>` with the value in your `.env`. The token allows transfers of up to 100000 cents from Alice's account, for one day.

```sh
ADMIN_API_KEY='<ADMIN_API_KEY>'
EXPIRES_AT=$(($(date +%s) + 86400))

curl -s -w '\nHTTP %{http_code}\n' http://localhost:4000/api/root-tokens \
  -H "Authorization: Bearer $ADMIN_API_KEY" \
  -H "Content-Type: application/json" \
  -d '{
    "audience_did": "'"$ALICE"'",
    "expires_at": '"$EXPIRES_AT"',
    "capabilities": [{
      "with": "pix://accounts/alice",
      "can": "pix/transfer",
      "caveats": [{"field": "amount_cents", "op": "lte", "value": 100000}]
    }]
  }' > "$DEMO/issue.txt"

cat "$DEMO/issue.txt"
head -1 "$DEMO/issue.txt" | jq -r .token > "$DEMO/root.jwt"
```

```text
{"token":"<ROOT_TOKEN>","expires_at":1798069732,"jti":"qkWNBKvAWTN3cBiMHCbdxg","audience_did":"<ALICE_DID>","not_before":1797983332,"issuer_did":"<ISSUER_DID>"}
HTTP 201
```

### 4. Delegate offline

Alice gives Bob a smaller amount and a fixed recipient, for one hour. Bob gives Carol an even smaller amount, for 30 minutes. Neither step calls the server.

```sh
attenuate delegate --token "$DEMO/root.jwt" --key "$DEMO/alice.key" \
  --audience "$BOB" --ttl 1h \
  --caveat amount_cents lte 20000 \
  --caveat recipient_id eq '"recipient-42"' \
  --out "$DEMO/bob.jwt"

attenuate delegate --token "$DEMO/bob.jwt" --key "$DEMO/bob.key" \
  --audience "$CAROL" --ttl 30m \
  --caveat amount_cents lte 15000 \
  --out "$DEMO/carol.jwt"
```

Trying to widen what was received is refused:

```sh
attenuate delegate --token "$DEMO/bob.jwt" --key "$DEMO/bob.key" \
  --audience "$CAROL" --ttl 30m \
  --caveat amount_cents lte 50000
```

```text
error: caveat_widened: delegation refused
```

The CLI is not what enforces this: the server checks every link again.

### 5. Verify an accepted and a denied request

Define a helper that sends Alice's transfer to the server, with the token file and the amount as arguments:

```sh
authorize() {
  curl -s -w '\nHTTP %{http_code}\n' http://localhost:4000/api/authorizations/verify \
    -H "Authorization: Bearer $(cat "$DEMO/$1")" \
    -H "Content-Type: application/json" \
    -d '{
      "requested_resource": "pix://accounts/alice",
      "requested_action": "pix/transfer",
      "request_context": {"amount_cents": '"$2"', "recipient_id": "recipient-42"}
    }'
}
```

Carol asks for 12000 cents, within every limit:

```sh
authorize carol.jwt 12000
```

```text
{"authorization_result":"accepted","granted_capability":{"with":"pix://accounts/alice","can":"pix/transfer","caveats":[{"value":"recipient-42","op":"eq","field":"recipient_id"},{"value":15000,"op":"lte","field":"amount_cents"}]}}
HTTP 200
```

Then 18000, which Bob could ask for but Carol cannot:

```sh
authorize carol.jwt 18000
```

```text
{"authorization_result":"denied","denial_reason":"caveat_not_satisfied","failed_link_index":2}
HTTP 403
```

Links are numbered from the root, so link 2 is the one Bob signed for Carol.

### 6. Revoke the middle link

A link is revoked by its `jti`. Read the link between Alice and Bob (index 1) from Carol's token:

```sh
LINK=$(attenuate inspect --token "$DEMO/carol.jwt" | jq '.links[1]')
JTI=$(printf '%s' "$LINK" | jq -r .jti)
LINK_EXPIRES_AT=$(printf '%s' "$LINK" | jq .exp)

curl -s -w '\nHTTP %{http_code}\n' http://localhost:4000/api/revocations \
  -H "Authorization: Bearer $ADMIN_API_KEY" \
  -H "Content-Type: application/json" \
  -d '{
    "jti": "'"$JTI"'",
    "expires_at": '"$LINK_EXPIRES_AT"',
    "revoked_by_did": "'"$ALICE"'",
    "revocation_reason": "Bob no longer needs access"
  }'
```

```text
{"inserted_at":"2026-12-22T23:48:52.200415Z","jti":"nSs2XfPaq5N8fjuPmDUs2Q"}
HTTP 201
```

The request that was accepted before is now denied, although Carol's own link was never revoked:

```sh
authorize carol.jwt 12000
```

```text
{"authorization_result":"denied","denial_reason":"token_revoked","failed_link_index":1}
HTTP 403
```

Alice's root token sits above the revoked link and still works:

```sh
authorize root.jwt 12000
```

```text
{"authorization_result":"accepted","granted_capability":{"with":"pix://accounts/alice","can":"pix/transfer","caveats":[{"value":100000,"op":"lte","field":"amount_cents"}]}}
HTTP 200
```

### 7. See the decisions in the dashboard

Open <http://localhost:4000/dashboard/decisions> and sign in with `DASHBOARD_USERNAME` and `DASHBOARD_PASSWORD`. Each decision shows its chain and, when denied, the reason and the link that failed.

<!-- screenshot: dashboard decisions -->

### Cleaning up

The demo writes to your development database (`attenuate_dev`): the identity, the root token, the observed delegations, the revocation and the decisions stay there. To start over, stop the server and run:

```sh
mix ecto.reset
```

This **drops the whole development database**, including anything you created outside the demo, then creates it again with only the server issuer. Cached revocations in Redis expire together with their links. The demo keys and tokens are in the temporary directory `$DEMO`; delete it when you are done.

## Specification and test vectors

- [`spec/token-format.md`](spec/token-format.md): the token format, the operators, the attenuation rules and the order of the checks.
- [`spec/vectors/`](spec/vectors/): accepted and denied cases. The Rust crate (`cargo test`) and the NIF (`mix test`) must reach the same result on all of them.
- [`spec/tools/generate_vectors.exs`](spec/tools/generate_vectors.exs): regenerates the vectors. The keys in `spec/vectors/keys.json` are public test keys and must never be used anywhere else.

## Security

### What is protected

- **Issuing and revoking** (`POST /api/root-tokens` and `POST /api/revocations`) require `Authorization: Bearer <ADMIN_API_KEY>`, with a key of at least 32 characters.
- **The dashboard** (`/dashboard`) requires HTTP Basic authentication, with a password of at least 32 characters.
- **Verification** (`POST /api/authorizations/verify`) needs no other credential: the token is the credential. The server only accepts chains that start at a trusted issuer.
- **Parsing is strict:** duplicate keys, unknown fields, unknown operators and unexpected types deny the request. Chains are limited to 5 links and 16 KiB.

The setup above is for development and speaks plain HTTP. In development, Phoenix LiveDashboard is also served at `/dev/dashboard` without authentication, on the loopback interface only.

### Known limitations

- **Bearer token, no proof of possession.** Whoever holds the chain can use it; the server does not ask for proof of the last audience's private key. Protect tokens in transit and at rest, and keep them short-lived.
- **`revoked_by_did` is declared, not proven.** The admin API key authenticates the call, not the identity named in it. The server only checks that this identity exists, not that it signed any link of the chain.
- **No key rotation** within a `did:key`: changing a key means changing the identity.
- **No clock tolerance:** `nbf` and `exp` are compared exactly with the server's clock.

## License

To be defined.
