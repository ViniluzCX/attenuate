defmodule Attenuate.NativeTest do
  use ExUnit.Case, async: true

  alias Attenuate.{Native, Vectors}

  setup_all do
    path = Enum.find(Vectors.paths(), &(&1 =~ "accepted-two-links-payment"))
    %{vector: Vectors.read!(path)}
  end

  defp call(vector, overrides) do
    arguments = %{
      token: vector["token"],
      request: %{
        with: vector["request"]["requested_resource"],
        can: vector["request"]["requested_action"],
        context: vector["request"]["request_context"]
      },
      trusted: vector["trusted_root_issuers"],
      revoked: vector["revoked_jtis"],
      time: vector["verification_time"]
    }

    a = Map.merge(arguments, Map.new(overrides))
    Native.verify_chain(a.token, a.request, a.trusted, a.revoked, a.time)
  end

  test "returns the leaf capability that authorized the request", %{vector: vector} do
    assert {:accepted, %{with: "pix://accounts/123", can: "transfer", caveats: caveats}, _links} =
             call(vector, [])

    assert %{field: "amount_cents", op: "lte", value: 20_000} in caveats
  end

  test "bad arguments are errors, not exceptions", %{vector: vector} do
    request = %{with: "pix://accounts/123", can: "transfer", context: %{}}

    for overrides <- [
          [token: 123],
          [request: nil],
          [request: Map.delete(request, :can)],
          [request: %{request | context: []}],
          [request: %{request | context: %{amount_cents: 1}}],
          [trusted: nil],
          [revoked: [1]],
          [time: nil],
          [time: 1.5]
        ] do
      assert call(vector, overrides) == {:error, :invalid_argument}, inspect(overrides)
    end
  end

  test "a token that is not UTF-8 is malformed", %{vector: vector} do
    assert call(vector, token: <<0xFF, 0x00>>) == {:denied, :malformed_token, nil, []}
  end

  test "context values of other types satisfy no caveat", %{vector: vector} do
    for amount <- [15_000.0, nil, :some_atom, [1], 100_000_000_000_000_000_000] do
      request = %{
        with: "pix://accounts/123",
        can: "transfer",
        context: %{"amount_cents" => amount, "recipient_key" => "shop@example.com"}
      }

      assert {:denied, :caveat_not_satisfied, 1, _links} = call(vector, request: request),
             inspect(amount)
    end
  end
end
