# Generator for the test vectors in spec/vectors/.
#
# Disposable script: it exists only to produce real Ed25519 signatures in a
# reproducible way. The source of truth for the format is spec/token-format.md;
# the vectors are the output. Deleting this script does not affect the spec or the
# vectors already generated.
#
# Usage (from the repository root, no dependencies besides Elixir/OTP):
#
#     elixir spec/tools/generate_vectors.exs
#
# It is deterministic: keys come from fixed seeds (SHA-256 of a label) and Ed25519
# uses no randomness, so running it again regenerates exactly the same bytes.
# The script deletes and recreates spec/vectors/keys.json and the accepted-*.json
# and denied-*.json files. Nothing else is touched.
#
# The generated keys are TEST-ONLY and must never be used outside the vectors.

defmodule Json do
  @moduledoc false
  # Minimal encoder that preserves key order and allows duplicate keys (needed by
  # the duplicate-key vectors). Objects are {:obj, [{key, value}]}.
  # {:raw, text} injects a JSON literal as is (e.g. an invalid decimal number).

  def obj(pairs), do: {:obj, pairs}

  def encode({:obj, pairs}) do
    "{" <> Enum.map_join(pairs, ",", fn {k, v} -> string(k) <> ":" <> encode(v) end) <> "}"
  end

  def encode({:raw, text}), do: text
  def encode(list) when is_list(list), do: "[" <> Enum.map_join(list, ",", &encode/1) <> "]"
  def encode(true), do: "true"
  def encode(false), do: "false"
  def encode(nil), do: "null"
  def encode(int) when is_integer(int), do: Integer.to_string(int)
  def encode(bin) when is_binary(bin), do: string(bin)

  def string(bin) do
    escaped = for <<c <- bin>>, into: "", do: escape(c)
    "\"" <> escaped <> "\""
  end

  defp escape(?"), do: "\\\""
  defp escape(?\\), do: "\\\\"

  defp escape(c) when c < 0x20,
    do: "\\u" <> String.pad_leading(Integer.to_string(c, 16), 4, "0")

  defp escape(c), do: <<c>>

  # Human-readable form for the vector files (2 spaces, lists of scalars on one line).
  def pretty(term), do: pretty(term, 0) <> "\n"

  defp pretty({:obj, []}, _), do: "{}"

  defp pretty({:obj, pairs}, ind) do
    pad = String.duplicate("  ", ind + 1)

    body =
      Enum.map_join(pairs, ",\n", fn {k, v} -> pad <> string(k) <> ": " <> pretty(v, ind + 1) end)

    "{\n" <> body <> "\n" <> String.duplicate("  ", ind) <> "}"
  end

  defp pretty([], _), do: "[]"

  defp pretty(list, ind) when is_list(list) do
    if Enum.all?(list, &scalar?/1) do
      "[" <> Enum.map_join(list, ", ", &encode/1) <> "]"
    else
      pad = String.duplicate("  ", ind + 1)

      "[\n" <>
        Enum.map_join(list, ",\n", &(pad <> pretty(&1, ind + 1))) <>
        "\n" <> String.duplicate("  ", ind) <> "]"
    end
  end

  defp pretty(other, _), do: encode(other)

  defp scalar?({:obj, _}), do: false
  defp scalar?(list) when is_list(list), do: false
  defp scalar?(_), do: true
end

defmodule Keys do
  @moduledoc false
  @alphabet "123456789ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz"

  # Deterministic Ed25519 key from a label. TEST ONLY.
  def derive(label) do
    seed = :crypto.hash(:sha256, "attenuate-test-vector-key:" <> label)
    {pub, priv} = :crypto.generate_key(:eddsa, :ed25519, seed)
    ^priv = seed
    identity = public_identity(pub)
    true = String.starts_with?(identity.did, "did:key:z6Mk")
    Map.merge(identity, %{key_label: label, seed: seed, pub: pub, priv: priv})
  end

  # The did:key and kid of any 32 public key bytes, usable or not.
  def public_identity(pub) do
    fragment = "z" <> base58(<<0xED, 0x01>> <> pub)
    did = "did:key:" <> fragment
    %{did: did, kid: did <> "#" <> fragment}
  end

  def sign(key, msg), do: :crypto.sign(:eddsa, :none, msg, [key.priv, :ed25519])
  def verify(key, msg, sig), do: :crypto.verify(:eddsa, :none, msg, sig, [key.pub, :ed25519])

  defp base58(bin) do
    zeros = leading_zeros(bin)
    digits = encode_int(:binary.decode_unsigned(bin), [])
    String.duplicate("1", zeros) <> List.to_string(digits)
  end

  defp leading_zeros(<<0, rest::binary>>), do: 1 + leading_zeros(rest)
  defp leading_zeros(_), do: 0

  defp encode_int(0, acc), do: acc

  defp encode_int(n, acc),
    do: encode_int(div(n, 58), [:binary.at(@alphabet, rem(n, 58)) | acc])
end

defmodule Gen do
  @moduledoc false

  @now 1_798_000_000
  @day 86_400
  @labels ~w(issuer alice bob carol dave erin frank mallory eve)

  @pix "pix://accounts/123"
  @docs "file:///home/ana/docs/"
  @api "https://api.internal.example/reports/"
  @recipients ["ana@example.com", "shop@example.com", "bakery@example.com"]

  # The identity point of Ed25519: a public key of order 1. It has no private key.
  @identity_point <<1, 0::248>>

  # ---------------------------------------------------------------- utilities

  defp key(label), do: Process.get(:keys) |> Map.fetch!(label)
  defp b64(bin), do: Base.url_encode64(bin, padding: false)

  defp jti(label) do
    <<id::binary-size(16), _::binary>> = :crypto.hash(:sha256, "attenuate-test-vector-jti:" <> label)
    b64(id)
  end

  defp cap_pairs(with, can, caveats),
    do: [{"with", with}, {"can", can}, {"caveats", caveats}]

  defp cap(with, can, caveats), do: Json.obj(cap_pairs(with, can, caveats))
  defp cv_pairs(field, op, value), do: [{"field", field}, {"op", op}, {"value", value}]
  defp cv(field, op, value), do: Json.obj(cv_pairs(field, op, value))

  defp header_pairs(signer),
    do: [{"alg", "EdDSA"}, {"typ", "cap+jwt"}, {"kid", key(signer).kid}]

  defp claim_pairs(l, prf) do
    [
      {"iss", key(Map.get(l, :iss, l.signer)).did},
      {"aud", key(l.aud).did},
      {"nbf", l.nbf},
      {"exp", l.exp},
      {"jti", jti(l.jti)},
      {"att", l.att},
      {"prf", prf}
    ]
  end

  # Compact JWS signed by `signer`. Checks its own signature when generating.
  defp jws(header, payload, signer) do
    input = b64(Json.encode(header)) <> "." <> b64(Json.encode(payload))
    sig = Keys.sign(signer, input)
    true = Keys.verify(signer, input, sig)
    input <> "." <> b64(sig)
  end

  defp build(l, prf),
    do: jws(Json.obj(header_pairs(l.signer)), Json.obj(claim_pairs(l, prf)), key(l.signer))

  # Builds the chain from the root to the leaf; each link carries the previous one in prf.
  defp chain(links) do
    {tokens, _} =
      Enum.map_reduce(links, [], fn l, prf ->
        t = build(l, prf)
        {t, [t]}
      end)

    tokens
  end

  defp leaf(tokens), do: List.last(tokens)

  defp root(signer, aud, jti, att, o \\ []),
    do:
      Map.merge(
        %{signer: signer, aud: aud, jti: jti, att: att, nbf: @now - 3600, exp: @now + 7 * @day},
        Map.new(o)
      )

  defp child(signer, aud, jti, att, o \\ []),
    do:
      Map.merge(
        %{signer: signer, aud: aud, jti: jti, att: att, nbf: @now - 600, exp: @now + 3600},
        Map.new(o)
      )

  defp req(resource, action, ctx_pairs) do
    Json.obj([
      {"requested_resource", resource},
      {"requested_action", action},
      {"request_context", Json.obj(ctx_pairs)}
    ])
  end

  # ---------------------------------------------- tampering with a finished token

  defp flip_signature_char(token) do
    [h, p, s] = String.split(token, ".")
    c = String.at(s, 10)
    repl = if c == "A", do: "B", else: "A"
    h <> "." <> p <> "." <> binary_part(s, 0, 10) <> repl <> binary_part(s, 11, byte_size(s) - 11)
  end

  # Replaces text in the payload WITHOUT re-signing: the original signature stops matching.
  defp tamper_payload(token, from, to) do
    [h, p, s] = String.split(token, ".")
    json = Base.url_decode64!(p, padding: false)
    new = String.replace(json, from, to)
    true = new != json
    h <> "." <> b64(new) <> "." <> s
  end

  # ------------------------------------------------------ example capabilities

  # Payment
  defp pay_cap(limit, recipients),
    do:
      cap(@pix, "transfer", [
        cv("amount_cents", "lte", limit),
        cv("recipient_key", "in", recipients)
      ])

  defp pay_req(amount, recipient),
    do:
      req(@pix, "transfer", [{"amount_cents", amount}, {"recipient_key", recipient}])

  # File access
  defp file_cap(with, can, path_prefix, before),
    do:
      cap(with, can, [
        cv("file_path", "prefix", path_prefix),
        cv("request_time", "before", before)
      ])

  defp file_root_cap, do: file_cap(@docs, "files/*", "/home/ana/docs/", @now + 30 * @day)

  defp file_child_cap,
    do:
      file_cap(
        @docs <> "accounting/",
        "files/read",
        "/home/ana/docs/accounting/",
        @now + 7 * @day
      )

  @nf_path "/home/ana/docs/accounting/2026/invoice-001.pdf"
  defp file_req(action \\ "files/read"),
    do:
      req("file://" <> @nf_path, action, [{"file_path", @nf_path}, {"request_time", @now}])

  # Internal API
  defp api_root_cap,
    do:
      cap(@api, "*", [cv("tenant_id", "eq", "t-42"), cv("http_method", "in", ["GET", "POST"])])

  defp api_child_cap,
    do:
      cap(@api, "reports/read", [
        cv("tenant_id", "eq", "t-42"),
        cv("http_method", "in", ["GET"])
      ])

  defp api_req(ctx), do: req(@api <> "monthly", "reports/read", ctx)
  defp api_ctx_ok, do: [{"tenant_id", "t-42"}, {"http_method", "GET"}]

  # ------------------------------------------------------------------- output

  defp emit(dir, id, o) do
    true = String.starts_with?(id, Atom.to_string(o.result) <> "-")
    true = byte_size(o.token) <= 16 * 1024

    doc =
      Json.obj([
        {"vector_id", id},
        {"vector_description", o.description},
        {"example_domain", o.domain},
        {"verification_time", Map.get(o, :time, @now)},
        {"trusted_root_issuers", Map.get(o, :trusted, [key("issuer").did])},
        {"revoked_jtis", Enum.map(Map.get(o, :revoked, []), &jti/1)},
        {"token", o.token},
        {"request", o.request},
        {"expected_authorization_result", Atom.to_string(o.result)},
        {"expected_denial_reason", o[:reason]},
        {"expected_failed_link_index", o[:index]}
      ])

    File.write!(Path.join(dir, id <> ".json"), Json.pretty(doc))
  end

  defp write_keys(dir) do
    entries =
      for label <- @labels do
        k = key(label)

        Json.obj([
          {"key_label", label},
          {"seed_hex", Base.encode16(k.seed, case: :lower)},
          {"public_key_hex", Base.encode16(k.pub, case: :lower)},
          {"did", k.did},
          {"kid", k.kid}
        ])
      end

    doc =
      Json.obj([
        {"test_only_warning",
         "WARNING: these are TEST-ONLY keys. The seeds are public and derived from fixed labels. " <>
           "Never use these keys, nor derive keys the same way, outside the vectors in spec/vectors/. " <>
           "Any system that trusts them is compromised."},
        {"key_derivation",
         "seed = SHA-256(\"attenuate-test-vector-key:\" + key_label); the Ed25519 pair is generated from the seed; " <>
           "did = \"did:key:z\" + base58btc(0xED 0x01 + public_key); kid = did + \"#\" + the part after \"did:key:\"."},
        {"test_keys", entries}
      ])

    File.write!(Path.join(dir, "keys.json"), Json.pretty(doc))
  end

  # ------------------------------------------------------------------ vectors

  def run do
    keys = Map.new(@labels, &{&1, Keys.derive(&1)})
    # Not in @labels, so it is not listed in keys.json.
    Process.put(:keys, Map.put(keys, "small_order", Keys.public_identity(@identity_point)))
    dir = Path.expand("../vectors", __DIR__)
    File.mkdir_p!(dir)
    for f <- Path.wildcard(Path.join(dir, "{accepted,denied}-*.json")), do: File.rm!(f)
    write_keys(dir)

    accepted(dir)
    denied_chain_and_signature(dir)
    denied_attenuation(dir)
    denied_time_revocation_depth(dir)
    denied_format(dir)
    denied_request(dir)

    IO.puts("Vectors written to #{dir}")
    IO.puts("  accepted-*: #{length(Path.wildcard(Path.join(dir, "accepted-*.json")))}")
    IO.puts("  denied-*:   #{length(Path.wildcard(Path.join(dir, "denied-*.json")))}")
  end

  defp accepted(dir) do
    t =
      chain([
        root("issuer", "alice", "pay-root", [pay_cap(100_000, @recipients)]),
        child("alice", "bob", "pay-link1", [pay_cap(20_000, ["shop@example.com"])])
      ])

    emit(dir, "accepted-two-links-payment", %{
      domain: "payment",
      description:
        "Valid 2-link chain. The issuer gives Alice transfers up to 100000 to 3 recipients; " <>
          "Alice delegates to Bob up to 20000 to 1 recipient. The request is for 15000 to that recipient.",
      token: leaf(t),
      request: pay_req(15_000, "shop@example.com"),
      result: :accepted
    })

    t = chain([root("issuer", "alice", "api-root", [api_root_cap()])])

    emit(dir, "accepted-root-only-internal-api", %{
      domain: "internal_api",
      description: "A root token on its own (1 link, empty prf). The can \"*\" covers any requested action.",
      token: leaf(t),
      request: api_req([{"tenant_id", "t-42"}, {"http_method", "POST"}]),
      result: :accepted
    })

    t =
      chain([
        root("issuer", "alice", "file-root", [file_root_cap()]),
        child("alice", "bob", "file-l1", [
          file_cap(@docs <> "accounting/", "files/*", "/home/ana/docs/accounting/", @now + 30 * @day)
        ]),
        child("bob", "carol", "file-l2", [
          file_cap(@docs <> "accounting/2026/", "files/*", "/home/ana/docs/accounting/2026/", @now + 14 * @day)
        ]),
        child("carol", "dave", "file-l3", [
          file_cap(@docs <> "accounting/2026/", "files/read", "/home/ana/docs/accounting/2026/", @now + 14 * @day)
        ]),
        child("dave", "erin", "file-l4", [
          file_cap(@docs <> "accounting/2026/", "files/read", "/home/ana/docs/accounting/2026/", @now + 7 * @day)
        ])
      ])

    emit(dir, "accepted-five-links-at-depth-limit-file-access", %{
      domain: "file_access",
      description:
        "5-link chain (root + 4 delegations), exactly at the depth limit. Each link narrows " <>
          "the with by prefix, the can, or the caveats.",
      token: leaf(t),
      request: file_req(),
      result: :accepted
    })

    t =
      chain([
        root("issuer", "alice", "file-root", [file_root_cap()]),
        child("alice", "bob", "file-l1", [file_child_cap()])
      ])

    emit(dir, "accepted-narrow-with-and-can-file-access", %{
      domain: "file_access",
      description:
        "The child narrows the with by prefix (a subfolder, with the boundary at \"/\") and the can from " <>
          "\"files/*\" to \"files/read\". The caveats are equal or stricter.",
      token: leaf(t),
      request: file_req(),
      result: :accepted
    })

    t =
      chain([
        root("issuer", "alice", "api-root", [api_root_cap()]),
        child("alice", "bob", "api-l1", [
          cap(@api, "reports/read", [
            cv("tenant_id", "eq", "t-42"),
            cv("http_method", "eq", "POST"),
            cv("report_format", "in", ["pdf", "csv"])
          ])
        ])
      ])

    emit(dir, "accepted-eq-narrows-in-and-adds-caveat-internal-api", %{
      domain: "internal_api",
      description:
        "The parent has http_method in [GET, POST]. The child uses eq POST (a finite set that satisfies the parent) " <>
          "and adds a new caveat (report_format).",
      token: leaf(t),
      request: api_req([{"tenant_id", "t-42"}, {"http_method", "POST"}, {"report_format", "pdf"}]),
      result: :accepted
    })

    t =
      chain([
        root("issuer", "alice", "pay-root", [pay_cap(100_000, @recipients)]),
        child("alice", "bob", "pay-l1", [
          cap(@pix, "transfer", [
            cv("amount_cents", "in", [5_000, 10_000]),
            cv("recipient_key", "in", ["ana@example.com"])
          ])
        ])
      ])

    emit(dir, "accepted-finite-set-narrows-lte-payment", %{
      domain: "payment",
      description:
        "The parent has amount_cents lte 100000. The child uses amount_cents in [5000, 10000]: every value in " <>
          "the set satisfies the parent's lte, so it is a valid attenuation.",
      token: leaf(t),
      request: pay_req(10_000, "ana@example.com"),
      result: :accepted
    })
  end

  defp denied_chain_and_signature(dir) do
    pay_root = root("issuer", "alice", "pay-root", [pay_cap(100_000, @recipients)])
    pay_child = child("alice", "bob", "pay-link1", [pay_cap(20_000, ["shop@example.com"])])
    ok_req = pay_req(15_000, "shop@example.com")

    t = chain([pay_root, pay_child])

    emit(dir, "denied-tampered-leaf-signature-payment", %{
      domain: "payment",
      description: "One character of the last link's signature was changed. The signature no longer matches.",
      token: flip_signature_char(leaf(t)),
      request: ok_req,
      result: :denied,
      reason: "invalid_signature",
      index: 1
    })

    root_jws = build(pay_root, [])
    tampered_root = tamper_payload(root_jws, ~s("value":100000), ~s("value":900000))
    leaf_jws = build(pay_child, [tampered_root])

    emit(dir, "denied-tampered-root-claims-payment", %{
      domain: "payment",
      description:
        "The root token's limit was changed from 100000 to 900000 without re-signing. The last link is " <>
          "correctly signed and carries the tampered root; the failure is in the root's signature.",
      token: leaf_jws,
      request: ok_req,
      result: :denied,
      reason: "invalid_signature",
      index: 0
    })

    # alg "none": header with an invalid alg and an empty signature.
    header = Json.obj([{"alg", "none"}, {"typ", "cap+jwt"}, {"kid", key("alice").kid}])
    root_ok = build(pay_root, [])
    payload = Json.obj(claim_pairs(pay_child, [root_ok]))
    none_token = b64(Json.encode(header)) <> "." <> b64(Json.encode(payload)) <> "."

    emit(dir, "denied-algorithm-none-payment", %{
      domain: "payment",
      description: "The last link declares alg \"none\" and comes without a signature. Only EdDSA is accepted.",
      token: none_token,
      request: ok_req,
      result: :denied,
      reason: "invalid_header",
      index: 1
    })

    # Forged link: with the identity point as the public key, the signature
    # R = identity point, S = 0 satisfies non-strict verification for any message.
    # No private key takes part.
    weak_root = build(root("issuer", "small_order", "api-root", [api_root_cap()]), [])
    weak_link = child("small_order", "bob", "api-l1", [api_child_cap()])

    forged =
      b64(Json.encode(Json.obj(header_pairs("small_order")))) <>
        "." <>
        b64(Json.encode(Json.obj(claim_pairs(weak_link, [weak_root])))) <>
        "." <> b64(@identity_point <> <<0::256>>)

    emit(dir, "denied-small-order-key-internal-api", %{
      domain: "internal_api",
      description:
        "The root delegates to the did:key of the identity point, a public key of order 1, and the next link " <>
          "is forged with the signature R = identity point, S = 0, without any private key. Non-strict " <>
          "verification accepts it; strict verification (section 3) must reject it.",
      token: forged,
      request: api_req(api_ctx_ok()),
      result: :denied,
      reason: "invalid_signature",
      index: 1
    })

    t =
      chain([
        root("issuer", "alice", "api-root", [api_root_cap()]),
        child("eve", "bob", "api-l1", [api_child_cap()])
      ])

    emit(dir, "denied-audience-issuer-mismatch-internal-api", %{
      domain: "internal_api",
      description:
        "The root token was issued to Alice (aud), but the next link was signed and issued by Eve " <>
          "(iss). Eve's signature is valid; the problem is that the child's iss != the parent's aud.",
      token: leaf(t),
      request: api_req(api_ctx_ok()),
      result: :denied,
      reason: "issuer_audience_mismatch",
      index: 1
    })

    t =
      chain([
        root("mallory", "alice", "pay-root", [pay_cap(100_000, @recipients)]),
        pay_child
      ])

    emit(dir, "denied-untrusted-root-issuer-payment", %{
      domain: "payment",
      description:
        "A chain that is internally consistent and correctly signed, but whose root was issued by a key that is " <>
          "not in trusted_root_issuers.",
      token: leaf(t),
      request: ok_req,
      result: :denied,
      reason: "untrusted_root_issuer",
      index: 0
    })
  end

  defp denied_attenuation(dir) do
    file_root = root("issuer", "alice", "file-root", [file_root_cap()])
    pay_root = root("issuer", "alice", "pay-root", [pay_cap(100_000, @recipients)])

    two = fn root_link, child_caps, o ->
      leaf(chain([root_link, child("alice", "bob", "link1", child_caps, o)]))
    end

    case_ = fn id, domain, description, token, request, reason ->
      emit(dir, id, %{
        domain: domain,
        description: description,
        token: token,
        request: request,
        result: :denied,
        reason: reason,
        index: 1
      })
    end

    case_.(
      "denied-with-outside-prefix-file-access",
      "file_access",
      "The child asks for a with in another folder (file:///home/ana/photos/), outside the parent's prefix.",
      two.(file_root, [file_cap("file:///home/ana/photos/", "files/read", "/home/ana/docs/", @now + 7 * @day)], []),
      file_req(),
      "capability_widened"
    )

    boundary_root = root("issuer", "alice", "file-root", [file_cap("file:///home/ana/docs", "files/*", "/home/ana/docs", @now + 30 * @day)])

    case_.(
      "denied-with-prefix-boundary-file-access",
      "file_access",
      "The parent's with is file:///home/ana/docs (no trailing slash) and the child's is file:///home/ana/docs2/. " <>
        "It starts with the parent's text, but the boundary is not \"/\": it is not a per-segment prefix.",
      two.(boundary_root, [file_cap("file:///home/ana/docs2/", "files/read", "/home/ana/docs", @now + 7 * @day)], []),
      file_req(),
      "capability_widened"
    )

    read_root = root("issuer", "alice", "file-root", [file_cap(@docs, "files/read", "/home/ana/docs/", @now + 30 * @day)])

    case_.(
      "denied-can-widened-file-access",
      "file_access",
      "The parent only allows files/read; the child asks for files/*.",
      two.(read_root, [file_cap(@docs, "files/*", "/home/ana/docs/", @now + 7 * @day)], []),
      file_req(),
      "capability_widened"
    )

    case_.(
      "denied-lte-widened-payment",
      "payment",
      "The parent has amount_cents lte 100000; the child raises the limit to 500000.",
      two.(pay_root, [pay_cap(500_000, ["shop@example.com"])], []),
      pay_req(15_000, "shop@example.com"),
      "caveat_widened"
    )

    case_.(
      "denied-in-list-widened-payment",
      "payment",
      "The child adds to the in list a recipient that the parent did not have.",
      two.(pay_root, [pay_cap(20_000, ["shop@example.com", "other@example.com"])], []),
      pay_req(15_000, "shop@example.com"),
      "caveat_widened"
    )

    case_.(
      "denied-parent-caveat-removed-payment",
      "payment",
      "The child keeps the amount limit but omits the parent's recipient caveat. Removing a caveat widens.",
      two.(pay_root, [cap(@pix, "transfer", [cv("amount_cents", "lte", 20_000)])], []),
      pay_req(15_000, "shop@example.com"),
      "caveat_removed"
    )

    case_.(
      "denied-prefix-widened-file-access",
      "file_access",
      "The parent has file_path prefix /home/ana/docs/; the child uses the shorter prefix /home/ana/.",
      two.(file_root, [file_cap(@docs <> "accounting/", "files/read", "/home/ana/", @now + 7 * @day)], []),
      file_req(),
      "caveat_widened"
    )

    case_.(
      "denied-before-widened-file-access",
      "file_access",
      "The parent has request_time before now+30 days; the child extends it to now+60 days.",
      two.(file_root, [file_cap(@docs <> "accounting/", "files/read", "/home/ana/docs/accounting/", @now + 60 * @day)], []),
      file_req(),
      "caveat_widened"
    )

    case_.(
      "denied-exp-exceeds-parent-payment",
      "payment",
      "The child's exp is 1 hour greater than the parent's exp.",
      two.(pay_root, [pay_cap(20_000, ["shop@example.com"])], exp: pay_root.exp + 3600),
      pay_req(15_000, "shop@example.com"),
      "exp_exceeds_parent"
    )

    case_.(
      "denied-nbf-before-parent-payment",
      "payment",
      "The child's nbf is earlier than the parent's nbf.",
      two.(pay_root, [pay_cap(20_000, ["shop@example.com"])], nbf: pay_root.nbf - 60),
      pay_req(15_000, "shop@example.com"),
      "nbf_before_parent"
    )
  end

  defp denied_time_revocation_depth(dir) do
    pay_root = root("issuer", "alice", "pay-root", [pay_cap(100_000, @recipients)])
    pay_req_ok = pay_req(15_000, "shop@example.com")
    pay_child_caps = [pay_cap(20_000, ["shop@example.com"])]

    emit(dir, "denied-token-expired-payment", %{
      domain: "payment",
      description: "The last link's exp is 60 seconds before verification_time.",
      token: leaf(chain([pay_root, child("alice", "bob", "pay-l1", pay_child_caps, nbf: @now - 1800, exp: @now - 60)])),
      request: pay_req_ok,
      result: :denied,
      reason: "token_expired",
      index: 1
    })

    api_root = root("issuer", "alice", "api-root", [api_root_cap()])

    t =
      chain([
        api_root,
        child("alice", "bob", "api-l1", [api_child_cap()], nbf: @now - 1800, exp: @now - 60),
        child("bob", "carol", "api-l2", [api_child_cap()], nbf: @now - 600, exp: @now - 120)
      ])

    emit(dir, "denied-expired-middle-link-internal-api", %{
      domain: "internal_api",
      description:
        "3-link chain in which link 1 (the middle one) has expired, and link 2 has also expired because exp " <>
          "cannot exceed the parent's. The root is valid. The verifier checks every link and reports the first one that fails: 1.",
      token: leaf(t),
      request: api_req(api_ctx_ok()),
      result: :denied,
      reason: "token_expired",
      index: 1
    })

    emit(dir, "denied-token-not-yet-valid-payment", %{
      domain: "payment",
      description: "The root's nbf (and the child's) is 600 seconds in the future relative to verification_time.",
      token:
        leaf(
          chain([
            root("issuer", "alice", "pay-root", [pay_cap(100_000, @recipients)], nbf: @now + 600),
            child("alice", "bob", "pay-l1", pay_child_caps, nbf: @now + 600)
          ])
        ),
      request: pay_req_ok,
      result: :denied,
      reason: "token_not_yet_valid",
      index: 0
    })

    t =
      chain([
        api_root,
        child("alice", "bob", "api-l1", [api_child_cap()]),
        child("bob", "carol", "api-l2", [api_child_cap()])
      ])

    emit(dir, "denied-revoked-middle-link-internal-api", %{
      domain: "internal_api",
      description:
        "3-link chain, everything valid, but the jti of link 1 (the middle one) is in revoked_jtis. Revoking a " <>
          "link brings down the links that come after it.",
      token: leaf(t),
      revoked: ["api-l1"],
      request: api_req(api_ctx_ok()),
      result: :denied,
      reason: "token_revoked",
      index: 1
    })

    keys = ~w(issuer alice bob carol dave erin frank)

    links =
      keys
      |> Enum.chunk_every(2, 1, :discard)
      |> Enum.with_index()
      |> Enum.map(fn
        {[a, b], 0} -> root(a, b, "deep-0", [pay_cap(100_000, @recipients)])
        {[a, b], i} -> child(a, b, "deep-#{i}", [pay_cap(100_000, @recipients)])
      end)

    6 = length(links)

    emit(dir, "denied-chain-too-deep-payment", %{
      domain: "payment",
      description:
        "6-link chain (root + 5 delegations), one above the limit of 5. Every link is valid; " <>
          "the denial comes from the depth alone.",
      token: leaf(chain(links)),
      request: pay_req_ok,
      result: :denied,
      reason: "chain_too_deep"
    })
  end

  defp denied_format(dir) do
    pay_root_link = root("issuer", "alice", "pay-root", [pay_cap(100_000, @recipients)])
    root_jws = build(pay_root_link, [])
    child_l = child("alice", "bob", "pay-l1", [pay_cap(20_000, ["shop@example.com"])])
    ok_req = pay_req(15_000, "shop@example.com")

    # Builds the last link with a custom header/claims/capability/caveat and a valid signature.
    leaf_with = fn o ->
      header = Json.obj(o[:header] || header_pairs("alice"))
      pairs = o[:claims] || claim_pairs(child_l, [root_jws])
      jws(header, Json.obj(pairs), key("alice"))
    end

    emit_format = fn id, description, token, reason ->
      emit(dir, id, %{
        domain: "payment",
        description: description,
        token: token,
        request: ok_req,
        result: :denied,
        reason: reason
      })
    end

    cap_with = fn pairs -> claim_pairs(%{child_l | att: [Json.obj(pairs)]}, [root_jws]) end

    caveats_with = fn caveat_pairs ->
      cap_with.(
        cap_pairs(@pix, "transfer", [
          Json.obj(caveat_pairs),
          cv("recipient_key", "in", ["shop@example.com"])
        ])
      )
    end

    # Duplicate keys, at each level. The values differ so they do not look harmless.
    emit_format.(
      "denied-duplicate-key-in-header-payment",
      "Header with the typ key duplicated (cap+jwt and then JWT). A duplicate key at any level is malformed_token.",
      leaf_with.(header: header_pairs("alice") ++ [{"typ", "JWT"}]),
      "malformed_token"
    )

    emit_format.(
      "denied-duplicate-key-in-claims-payment",
      "Claims with a duplicated exp (the second value is 7 days greater). Parsers that keep the last value " <>
        "would accept an exp longer than the parent's.",
      leaf_with.(claims: claim_pairs(child_l, [root_jws]) ++ [{"exp", @now + 7 * @day}]),
      "malformed_token"
    )

    emit_format.(
      "denied-duplicate-key-in-capability-payment",
      "Capability with a duplicated can (transfer and then *).",
      leaf_with.(claims: cap_with.(cap_pairs(@pix, "transfer", [cv("amount_cents", "lte", 20_000)]) ++ [{"can", "*"}])),
      "malformed_token"
    )

    emit_format.(
      "denied-duplicate-key-in-caveat-payment",
      "Caveat with a duplicated value (20000 and then 900000).",
      leaf_with.(claims: caveats_with.(cv_pairs("amount_cents", "lte", 20_000) ++ [{"value", 900_000}])),
      "malformed_token"
    )

    # Fields outside the spec, at each level.
    emit_format.(
      "denied-unknown-field-in-header-payment",
      "Header with the jku field, which does not exist in v1. Unknown fields are rejected, not ignored.",
      leaf_with.(header: header_pairs("alice") ++ [{"jku", "https://example.invalid/keys.json"}]),
      "malformed_token"
    )

    emit_format.(
      "denied-unknown-claim-payment",
      "Claims with iat, a common JWT claim that is outside the v1 spec.",
      leaf_with.(claims: claim_pairs(child_l, [root_jws]) ++ [{"iat", @now - 600}]),
      "malformed_token"
    )

    emit_format.(
      "denied-unknown-field-in-capability-payment",
      "Capability with an extra field (extension) besides with, can and caveats.",
      leaf_with.(claims: cap_with.(cap_pairs(@pix, "transfer", [cv("amount_cents", "lte", 20_000)]) ++ [{"extension", true}])),
      "malformed_token"
    )

    emit_format.(
      "denied-unknown-field-in-caveat-payment",
      "Caveat with an extra field (negate) besides field, op and value.",
      leaf_with.(claims: caveats_with.(cv_pairs("amount_cents", "lte", 20_000) ++ [{"negate", true}])),
      "malformed_token"
    )

    # Numbers and types.
    emit_format.(
      "denied-decimal-monetary-value-payment",
      "The caveat's value is 150.50 (a decimal). Numbers in the token are integers only; monetary values use " <>
        "integers in the smallest unit (cents).",
      leaf_with.(claims: caveats_with.(cv_pairs("amount_cents", "lte", {:raw, "150.50"}))),
      "malformed_token"
    )

    emit_format.(
      "denied-lte-with-string-value-payment",
      "The caveat uses lte with a string value (\"20000\"). lte requires an integer.",
      leaf_with.(claims: caveats_with.(cv_pairs("amount_cents", "lte", "20000"))),
      "malformed_caveat"
    )

    emit_format.(
      "denied-negative-zero-caveat-value-payment",
      "The last link adds a caveat with value -0, correctly signed. The literal -0 is not allowed; an " <>
        "implementation that read it as 0 would accept this request.",
      leaf_with.(
        claims:
          cap_with.(
            cap_pairs(@pix, "transfer", [
              cv("amount_cents", "lte", 20_000),
              cv("recipient_key", "in", ["shop@example.com"]),
              cv("amount_cents", "gte", {:raw, "-0"})
            ])
          )
      ),
      "malformed_token"
    )

    # Unknown operator.
    api_root_link = root("issuer", "alice", "api-root", [api_root_cap()])

    t =
      chain([
        api_root_link,
        child("alice", "bob", "api-l1", [cap(@api, "reports/read", [cv("tenant_id", "matches", "t-.*")])])
      ])

    emit(dir, "denied-unknown-operator-internal-api", %{
      domain: "internal_api",
      description:
        "The caveat uses the operator matches, which does not exist. An unknown operator always denies; " <>
          "it is never ignored nor treated as \"no restriction\".",
      token: leaf(t),
      request: api_req(api_ctx_ok()),
      result: :denied,
      reason: "unknown_operator"
    })
  end

  defp denied_request(dir) do
    pay_t =
      chain([
        root("issuer", "alice", "pay-root", [pay_cap(100_000, @recipients)]),
        child("alice", "bob", "pay-l1", [pay_cap(20_000, ["shop@example.com"])])
      ])

    api_t =
      chain([
        root("issuer", "alice", "api-root", [api_root_cap()]),
        child("alice", "bob", "api-l1", [api_child_cap()])
      ])

    file_t =
      chain([
        root("issuer", "alice", "file-root", [file_root_cap()]),
        child("alice", "bob", "file-l1", [file_child_cap()])
      ])

    deny = fn id, domain, description, token, request, reason ->
      emit(dir, id, %{
        domain: domain,
        description: description,
        token: token,
        request: request,
        result: :denied,
        reason: reason,
        index: 1
      })
    end

    deny.(
      "denied-request-above-limit-payment",
      "payment",
      "Valid chain (limit 20000), but the request is for 30000.",
      leaf(pay_t),
      pay_req(30_000, "shop@example.com"),
      "caveat_not_satisfied"
    )

    deny.(
      "denied-request-missing-field-internal-api",
      "internal_api",
      "Valid chain, but the request context does not carry the tenant_id field required by a caveat.",
      leaf(api_t),
      api_req([{"http_method", "GET"}]),
      "caveat_field_missing"
    )

    deny.(
      "denied-request-method-not-allowed-internal-api",
      "internal_api",
      "Valid chain (http_method in [GET]), but the request uses DELETE.",
      leaf(api_t),
      api_req([{"tenant_id", "t-42"}, {"http_method", "DELETE"}]),
      "caveat_not_satisfied"
    )

    deny.(
      "denied-request-action-not-granted-file-access",
      "file_access",
      "Valid chain that only grants files/read; the request is files/write.",
      leaf(file_t),
      file_req("files/write"),
      "capability_not_granted"
    )

    deny.(
      "denied-request-resource-outside-with-file-access",
      "file_access",
      "Valid chain that grants reading in docs/accounting/; the request is for a photo in another folder.",
      leaf(file_t),
      req("file:///home/ana/photos/x.jpg", "files/read", [
        {"file_path", "/home/ana/photos/x.jpg"},
        {"request_time", @now}
      ]),
      "capability_not_granted"
    )
  end
end

Gen.run()
