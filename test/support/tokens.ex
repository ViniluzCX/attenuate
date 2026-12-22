defmodule Attenuate.TestTokens do
  @moduledoc """
  Signs chains valid at the current time, which the fixed vectors are not. Keys
  and `jti`s are random: TEST ONLY.
  """

  @alphabet ~c"123456789ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz"

  def key do
    {public_key, private_key} = :crypto.generate_key(:eddsa, :ed25519)
    fragment = "z" <> base58(<<0xED, 0x01>> <> public_key)

    %{
      public_key: public_key,
      private_key: private_key,
      did: "did:key:" <> fragment,
      kid: "did:key:" <> fragment <> "#" <> fragment
    }
  end

  def jti, do: Base.url_encode64(:crypto.strong_rand_bytes(16), padding: false)

  def capability(limit) do
    %{
      with: "pix://accounts/123",
      can: "transfer",
      caveats: [%{field: "amount_cents", op: "lte", value: limit}]
    }
  end

  @doc """
  A link signed by `issuer` for `audience`. `:parent` delegates from it and
  `:capabilities` replaces the one capability built from `:limit`.
  """
  def sign(issuer, audience, options \\ []) do
    now = System.os_time(:second)

    header = %{alg: "EdDSA", typ: "cap+jwt", kid: issuer.kid}

    claims = %{
      iss: issuer.did,
      aud: audience.did,
      nbf: Keyword.get(options, :nbf, now - 60),
      exp: Keyword.get(options, :exp, now + 3600),
      jti: Keyword.get_lazy(options, :jti, &jti/0),
      att:
        Keyword.get_lazy(options, :capabilities, fn ->
          [capability(Keyword.get(options, :limit, 20_000))]
        end),
      prf: options |> Keyword.get(:parent) |> List.wrap()
    }

    input = encode(header) <> "." <> encode(claims)

    signature =
      :crypto.sign(:eddsa, :none, input, [issuer.private_key, :ed25519])

    input <> "." <> Base.url_encode64(signature, padding: false)
  end

  defp encode(map), do: map |> Jason.encode!() |> Base.url_encode64(padding: false)

  defp base58(bytes), do: bytes |> :binary.decode_unsigned() |> digits([])

  defp digits(0, acc), do: List.to_string(acc)
  defp digits(n, acc), do: digits(div(n, 58), [Enum.at(@alphabet, rem(n, 58)) | acc])
end
