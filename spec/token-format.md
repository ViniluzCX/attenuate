# Token format (v1)

Specification of the attenuable capability token format. It is the contract between the Elixir and Rust implementations: both must reach the same result on the vectors in `spec/vectors/`. Any format change starts with this document and the vectors.

MUST, MUST NOT and MAY have their usual meaning in technical specifications.

## 1. Principles

- **The format is generic.** No domain field (amount, recipient, account, file path, HTTP method etc.) is part of the specification. The application that uses the library defines the field names of the caveats. The names that appear here (`amount_cents`, `file_path` and others) are examples only.
- **Attenuation only restricts.** A child link inherits all of its parent's caveats, may add new ones, and can never remove or loosen one. No attenuation widens permissions.
- **When in doubt, deny.** Unknown operator, unknown field, unexpected type, duplicate key: all of these deny the request. Nothing is silently ignored.
- **The verifier decides with what it receives.** The decision depends on the token, the list of trusted issuers, the list of revoked `jti`s, the verifier's time and the request. The specification involves no lookups in other services.

## 2. Encoding

- **Envelope:** compact JWS (RFC 7515): `base64url(header) "." base64url(claims) "." base64url(signature)`. Base64url without padding (`=`). The encoding MUST be canonical: decoding and encoding again must return the same text. Otherwise, `malformed_token`.
- **Signature:** Ed25519 (RFC 8032) over the ASCII bytes of `base64url(header) "." base64url(claims)`. It is 64 bytes long.
- **JSON:** strict (RFC 8259), in UTF-8. The header and the claims are objects.
- **A duplicate key in any object** (header, claims, capability or caveat) is `malformed_token`. Common parsers silently keep the last value, so the verifier needs a parser that detects duplicates.
- **An unknown field** is `malformed_token`: in the header, in the claims, in the capability and in the caveat. In v1 only the fields described here exist, and all fields described as required MUST be present. Future versions add fields by changing the format version (`typ`), not implicitly.
- **Numbers:** decimal integers only, of the form `-?(0|[1-9][0-9]*)`, with no fractional part, no exponent and no `-0`, with absolute value up to 2^53 − 1 (9007199254740991). Any other numeric literal is `malformed_token`. This avoids rounding differences between Elixir and Rust.
- **Monetary values** MUST be represented as **integers in the smallest unit of the currency** (for example, cents: R$ 150.00 is `15000`). Never as a decimal (`150.50`) nor as a floating point. The specification defines no monetary fields; this is the representation rule for any application that puts amounts in caveats.
- **Strings:** compared byte by byte in UTF-8, with no Unicode normalization and no distinction beyond the exact text.
- **Size:** the whole token (the leaf with the entire nested chain) is at most 16 KiB.

## 3. Header

Exactly these three fields, all required:

| Field | Value |
| --- | --- |
| `alg` | `"EdDSA"`, exact comparison. `none`, `HS256` and any other value are denied. |
| `typ` | `"cap+jwt"`. Prevents an ordinary JWT from being accepted as a capability token. |
| `kid` | `"<iss>#<fragment>"`, where `<fragment>` is what comes after `did:key:` in `iss`. If it does not match the token's own `iss`, the header is invalid. |

```json
{"alg":"EdDSA","typ":"cap+jwt","kid":"did:key:z6Mk…#z6Mk…"}
```

In v1 only `did:key` with Ed25519 exists. The public key that verifies a link is the one contained in that link's own `iss` (multicodec `0xED 0x01` + 32 bytes, in base58btc with the `z` prefix). So a link delegated offline is verified without any database lookup. Key rotation is not part of v1: changing an issuer's key means changing the DID.

**Strict Ed25519 verification.** A verifier MUST reject, as `invalid_signature`: a public key or a signature point `R` of small order, a scalar `S` that is not reduced, and a public key that is not a valid point of the curve. Lax verification accepts signatures that anyone can forge for a small-order key.

## 4. Claims

All required.

| Claim | Format |
| --- | --- |
| `iss` | Ed25519 `did:key` of whoever signs this link. |
| `aud` | Ed25519 `did:key` of whoever receives this link. A single value, not an array. |
| `nbf` | Integer, Unix seconds. The link is valid from this instant on, inclusive. |
| `exp` | Integer, Unix seconds. The link stops being valid at this instant (`exp` itself is not valid). `nbf` ≤ `exp`. |
| `jti` | 16 random bytes in base64url, 22 characters. Identifies the link for revocation. |
| `att` | Non-empty array of capabilities (section 5). |
| `prf` | Array of proofs. At the root it is `[]`. In a delegated link it has exactly 1 item: the complete compact JWS of the parent link. |

An `iss` or `aud` that is not a well-formed Ed25519 `did:key` is `malformed_token`.

## 5. Capability

```json
{ "with": "<resource URI>", "can": "<action>", "caveats": [ { "field": "...", "op": "...", "value": ... } ] }
```

All three fields are required. `caveats` may be `[]`, which means "no additional restriction".

### 5.1 `with`: resource

An absolute URI (RFC 3986, with a scheme), as a string. It MUST NOT contain: a space or control character, `#`, `\`, a path segment equal to `.` or `..`, or the sequences `%2e` and `%2f` (in any case). The reason is to prevent a prefix from "covering" a path that escapes it once decoded. The spec neither decodes nor normalizes URIs: it compares the text.

**Prefix coverage.** `P` covers `C` when:

- `C == P`, or
- `C` starts with `P` and, at the boundary, either `P` ends in `/`, or the next character of `C` is `/`.

Examples, with `P = file:///home/ana/docs`: it covers `file:///home/ana/docs` and `file:///home/ana/docs/a.pdf`; it does not cover `file:///home/ana/docs2/`. With `P = file:///home/ana/docs/`: it covers `file:///home/ana/docs/a.pdf`.

### 5.2 `can`: action

A string that is `*` (any action) or a sequence of segments `[A-Za-z0-9._-]+` separated by `/`, with an optional trailing `/*` (`files/read`, `files/*`, `*`). The `*` appears nowhere else.

**Coverage.** `P` covers `C` when:

- `P == "*"`, or
- `C == P`, or
- `P` ends in `/*` and `C` starts with `P` without the final `*` (`files/*` covers `files/read`, `files/write/x` and `files/*`, but does not cover `files` nor `*`).

The action of a request is concrete: it has no `*`.

## 6. Caveat

```json
{ "field": "amount_cents", "op": "lte", "value": 20000 }
```

- `field`: a non-empty string, a name chosen by the application. The spec reserves no name.
- `op`: one of the operators below. Any other value is `unknown_operator`.
- `value`: the comparison value, with the type required by the operator. A wrong type, `null` or an object is `malformed_caveat`.

The caveat is evaluated against the **request context**: a flat JSON object, `{ "<field>": value }`, supplied by the application. The lookup is by the exact name of the `field`. Numbers in the context must also be integers.

### 6.1 Operators

`x` is the value of `field` in the context and `v` is the caveat's `value`.

| Operator | `value` | The request satisfies it when | Attenuation (the child needs a caveat with the same operator and) |
| --- | --- | --- | --- |
| `lte` | integer | `x` is an integer and `x ≤ v` | `w ≤ v` |
| `lt` | integer | `x` is an integer and `x < v` | `w ≤ v` |
| `gte` | integer | `x` is an integer and `x ≥ v` | `w ≥ v` |
| `gt` | integer | `x` is an integer and `x > v` | `w ≥ v` |
| `eq` | string, integer or boolean | `x` has the same type and `x == v` | `w == v` |
| `in` | non-empty array of scalars (string, integer or boolean), all of the same type, treated as a set | `x` has the same type and `x ∈ v` | `W ⊆ V` |
| `prefix` | string | `x` is a string and starts with `v` (UTF-8 bytes) | `w` starts with `v` |
| `before` | integer, Unix seconds | `x` is an integer and `x < v` | `w ≤ v` |
| `after` | integer, Unix seconds | `x` is an integer and `x > v` | `w ≥ v` |

`before` and `after` compare a context field like any other. The verifier does not inject a clock into them: the application puts the request time in whichever field it chooses. So `before`/`after` apply to the instant of the request, whereas `nbf`/`exp` apply to the verifier's time.

### 6.2 Evaluation

- A field missing from the context: the request is denied with `caveat_field_missing`.
- A field present with the wrong type for the operator, or a value that does not satisfy it: `caveat_not_satisfied`.
- A caveat whose `field` is not in the context is never "ignored".

### 6.3 Implication (the basis of attenuation)

A child caveat `r` **implies** a parent caveat `q` when both have the same `field` and one of these conditions holds:

1. **Same operator, equal or stricter value**, according to the last column of the table in 6.1.
2. **`r` is `eq` or `in`** (a finite set) and every value of `r` satisfies `q`, evaluating `q` with `x` equal to that value. Examples: child `in [5000, 10000]` implies parent `lte 100000`; child `eq "POST"` implies parent `in ["GET","POST"]`.

Any other combination (for example, a child `lt` against a parent `lte`) is NOT considered implication in v1, even when it would be mathematically safe. This is deliberately conservative: it may reject a legitimate attenuation, but it never accepts one that widens.

## 7. Attenuation between links

Let `parent` and `child` be two consecutive links. The child is a valid attenuation of the parent when:

1. **Capabilities.** For each capability `c` of the child there is a capability `p` of the parent (a single one, not the union of several) such that `p.with` covers `c.with` and `p.can` covers `c.can`. Otherwise: `capability_widened`. The child may drop capabilities of the parent, but may not have a capability without coverage.
2. **Caveat inheritance.** For each caveat `q` of `p` there is a caveat `r` of `c` that implies `q` (6.3). The child's caveats that imply none of the parent's are additions, always allowed. When it fails:
   - there is no caveat of `c` with the `field` of `q`: `caveat_removed`;
   - there is a caveat with the `field`, but none implies `q`: `caveat_widened`.
3. **Validity.** `child.exp ≤ parent.exp` (otherwise `exp_exceeds_parent`) and `child.nbf ≥ parent.nbf` (otherwise `nbf_before_parent`).

When more than one capability of the parent covers `c`, one passing is enough. If none passes, the reason comes from the first of them, in `att` order, and within it from the first caveat that fails, in `caveats` order. When verifying a link, the order is: capabilities and caveats, then `exp`, then `nbf`.

## 8. The chain

- The root is issued by a trusted issuer and has `prf: []`.
- Each delegation creates a new token: `iss` is whoever delegates (the parent token's `aud`), `prf` is `[<complete JWS of the parent>]`, and the token is signed with the `iss` key.
- The parent's JWS is **nested** inside the child's claims. The client sends only the leaf token (`Authorization: Bearer <leaf>`) and the entire chain comes with it.
- Links are numbered from the root: **root = 0**, leaf = n − 1.
- The chain is linear. A `prf` with more than one item is `malformed_token` in v1.
- **Maximum depth: 5 links**, counting the root (at most 4 delegations). Six or more links is `chain_too_deep`.

## 9. Verification

### 9.1 Inputs

| Input | Description |
| --- | --- |
| `token` | The leaf JWS, with the chain nested. |
| `trusted_root_issuers` | List of `did:key`s accepted as the issuer of the root. |
| `revoked_jtis` | List of revoked `jti`s. |
| `verification_time` | The verifier's time, in Unix seconds. It is an input so that the decision is deterministic. |
| Request | `requested_resource` (URI), `requested_action` (concrete action) and `request_context` (flat object). |

### 9.2 Order of the checks

The checks run in order and **stop at the first failure**. When a check walks the links, it goes from the root (0) to the leaf and stops at the first link that fails.

1. **Structure.** Unnests the chain without verifying signatures: three parts per JWS, canonical base64url, strict JSON, duplicate keys, unknown or missing fields, formats of `iss`, `aud`, `jti`, `nbf`, `exp`, `with`, `can`, integer numbers, the format of the caveats and known operators. Failures: `malformed_token`, `unknown_operator`, `malformed_caveat`, `chain_too_deep`. The depth is checked while unnesting, before any cryptography. The signature part MAY be empty at this step; it is checked at step 2.
2. **Header and signature, per link.** First `alg`, `typ` and `kid` (`invalid_header`), then the Ed25519 signature, verified strictly (section 3), with the key contained in that link's `iss` (`invalid_signature`).
3. **Origin of the links.** First the root's `iss` must be in `trusted_root_issuers` (`untrusted_root_issuer`). Then, for each link `i ≥ 1`, the `iss` of link `i` must equal the `aud` of link `i − 1` (`issuer_audience_mismatch`).
4. **Attenuation, per pair of links** (section 7): `capability_widened`, `caveat_removed`, `caveat_widened`, `exp_exceeds_parent`, `nbf_before_parent`.
5. **Validity, per link.** `nbf ≤ verification_time < exp`. Before `nbf`: `token_not_yet_valid`. At or after `exp`: `token_expired`. **It applies to every link in the chain**, not only the leaf.
6. **Revocation, per link.** If the `jti` of **any** link is in `revoked_jtis`: `token_revoked`. Revoking a link brings down everything delegated from it, because the links below carry that link in their chain.
7. **Request against the leaf.** Since attenuation already guarantees that the leaf is the most restrictive in the chain, only it is evaluated. The candidate capabilities are those of the leaf whose `with` covers `requested_resource` and whose `can` covers `requested_action` (the same coverage as in 5.1 and 5.2; an invalid resource is covered by no one). With no candidate: `capability_not_granted`. If some candidate has all of its caveats satisfied by the `request_context`, the request is **accepted**. Otherwise, the reason comes from the first candidate, in `att` order, and from the first caveat that fails, in `caveats` order: `caveat_field_missing` or `caveat_not_satisfied`.

### 9.3 Result

The result is `accepted` or `denied`. When `denied`, it comes with a `denial_reason` and a link index:

| `denial_reason` | Step | Link index |
| --- | --- | --- |
| `malformed_token` | 1 | `null` |
| `unknown_operator` | 1 | `null` |
| `malformed_caveat` | 1 | `null` |
| `chain_too_deep` | 1 | `null` |
| `invalid_header` | 2 | the link with the invalid header |
| `invalid_signature` | 2 | the link with the invalid signature |
| `untrusted_root_issuer` | 3 | `0` |
| `issuer_audience_mismatch` | 3 | link `i` whose `iss` does not match the parent's `aud` |
| `capability_widened` | 4 | the child link |
| `caveat_removed` | 4 | the child link |
| `caveat_widened` | 4 | the child link |
| `exp_exceeds_parent` | 4 | the child link |
| `nbf_before_parent` | 4 | the child link |
| `token_not_yet_valid` | 5 | the first link not yet valid |
| `token_expired` | 5 | the first expired link |
| `token_revoked` | 6 | the first revoked link |
| `capability_not_granted` | 7 | the leaf |
| `caveat_field_missing` | 7 | the leaf |
| `caveat_not_satisfied` | 7 | the leaf |

Failures at step 1 concern the token as a whole and do not point at a link (`null`). When accepted, the reason and the index are `null`. The `denial_reason` names are the same ones stored in the `authorization_decisions` table.

## 10. Limitations of v1

- **Bearer token.** Whoever holds the chain can use it: the spec does not require proof of possession of the leaf's `aud` key. It is up to the application to protect the token in transit and to store it carefully.
- **No key rotation** within a single DID (section 3).
- **No multiple proofs** in a link and no union of the parent's capabilities (sections 7 and 8).
- **Conservative implication** between different operators (section 6.3).
- **No clock tolerance.** `nbf` and `exp` are compared exactly with `verification_time`.

## 11. Test vectors

The vectors live in `spec/vectors/`, one JSON file per case. The Elixir and Rust tests read the same files (`accepted-*.json` and `denied-*.json`) and must reach the same result on all of them.

| Field | Content |
| --- | --- |
| `vector_id` | Identifier, equal to the file name without `.json`. |
| `vector_description` | What the case tests. |
| `example_domain` | `payment`, `file_access` or `internal_api`. Informational only; not part of the format. |
| `verification_time` | The verifier's time (Unix seconds). |
| `trusted_root_issuers` | Issuers accepted for the root. |
| `revoked_jtis` | Revoked `jti`s. |
| `token` | The leaf JWS, with the chain nested. |
| `request` | `requested_resource`, `requested_action` and `request_context`. |
| `expected_authorization_result` | `accepted` or `denied`. |
| `expected_denial_reason` | A `denial_reason` from section 9.3, or `null`. |
| `expected_failed_link_index` | The link index (root = 0) or `null`. |

The three domains of the examples (payment, file access and internal API) exist only to show that the same format serves different areas. None of their field names is part of the spec.

**Coverage.** There are vectors for all 19 `denial_reason` values. There are not yet vectors for: a `kid` that does not match the `iss`; a `typ` other than `cap+jwt`; a malformed `did:key`; non-canonical base64url; a `prf` with more than one item; a token above 16 KiB; a `with` or `can` outside the grammar; a revoked `jti` at the root. These cases must be added before the spec is considered complete.

### 11.1 Test keys

`spec/vectors/keys.json` holds the keys used to sign the vectors. **They are test-only keys. Their seeds are public, derived from fixed labels (`SHA-256("attenuate-test-vector-key:" + label)`), and they must never be used, nor derived the same way, outside the vectors.** The file itself repeats this warning in the `test_only_warning` field. Any system that trusts these keys is compromised.

### 11.2 How to regenerate the vectors

The script `spec/tools/generate_vectors.exs` produces the real signatures. It uses only Erlang/OTP's `:crypto`, with no dependencies. From the repository root:

```sh
elixir spec/tools/generate_vectors.exs
```

It is deterministic: keys come from fixed seeds and Ed25519 uses no randomness, so regenerating produces exactly the same files. The script deletes and recreates `keys.json`, `accepted-*.json` and `denied-*.json` and touches nothing else. It is disposable: it only serves to reproduce the vectors, and deleting it does not change the spec. To change a vector, edit the script (or the spec first, if it is a format change) and run it again.

In the attenuation-violation cases, the bad link is correctly signed. That way the signature passes and only the rule under test fails. The exceptions are the two tampering cases (`denied-tampered-*`) and the `alg: none` case, which fail on purpose at the signature or the header.
