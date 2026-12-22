defmodule Attenuate.JoseInteropTest do
  @moduledoc "Confirms that the tokens are standard JWS. JOSE is never used to authorize."
  use ExUnit.Case, async: true

  alias Attenuate.Vectors

  # Every link of the chain, from the leaf down to the root.
  defp chain(token) do
    %{"prf" => proofs} = token |> JOSE.JWS.peek_payload() |> Jason.decode!()
    [token | Enum.flat_map(proofs, &chain/1)]
  end

  test "JOSE verifies every link of the accepted vectors" do
    public_keys =
      Map.new(Vectors.test_keys(), fn key ->
        {key["did"], Base.decode16!(key["public_key_hex"], case: :lower)}
      end)

    accepted = Enum.filter(Vectors.paths(), &(Path.basename(&1) =~ ~r/^accepted-/))
    assert accepted != []

    for path <- accepted, link <- chain(Vectors.read!(path)["token"]) do
      %{"iss" => issuer} = link |> JOSE.JWS.peek_payload() |> Jason.decode!()
      jwk = JOSE.JWK.from_okp({:Ed25519, Map.fetch!(public_keys, issuer)})

      assert {true, _payload, _jws} = JOSE.JWS.verify_strict(jwk, ["EdDSA"], link)
    end
  end
end
