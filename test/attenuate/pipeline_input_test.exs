defmodule Attenuate.PipelineInputTest do
  use Attenuate.DataCase, async: false

  import Attenuate.IssuanceFixtures

  alias Attenuate.{Authorization, Revocations, TestTokens, Tokens}

  @moduletag :capture_log

  defp request_params do
    %{
      "token" => "t",
      "requested_resource" => "pix://accounts/123",
      "requested_action" => "transfer",
      "request_context" => %{}
    }
  end

  defp operations do
    [
      {Authorization.Input, &Authorization.authorize_request/1, :denial_reason, request_params()},
      {Revocations.Input, &Revocations.revoke/1, :revocation_error,
       revocation_params(TestTokens.jti(), TestTokens.key().did)},
      {Tokens.Input, &Tokens.issue_root_token/1, :issuance_error,
       issuance_params(TestTokens.key().did)}
    ]
  end

  defp atom_keys(params), do: Map.new(params, fn {key, value} -> {String.to_atom(key), value} end)

  test "params with string keys are cast to a typed struct" do
    for {input, _operation, _error_field, params} <- operations() do
      assert {:ok, %^input{}} = input.cast_params(params)
    end
  end

  test "atom keys, mixed keys and what is not a map are refused without raising" do
    for {input, operation, error_field, params} <- operations() do
      for invalid <- [atom_keys(params), Map.put(params, :extra, 1)] do
        assert input.cast_params(invalid) == {:error, :invalid_params}
        assert %{^error_field => :invalid_request} = operation.(invalid)
      end

      assert input.cast_params([]) == {:error, :invalid_params}
      assert input.cast_params(nil) == {:error, :invalid_params}
    end
  end

  test "an integer given as text is not cast" do
    [_, {_, revoke, _, revocation}, {_, issue, _, issuance}] = operations()
    later = System.os_time(:second) + 600

    assert %{revocation_error: :invalid_request} =
             revoke.(%{revocation | "expires_at" => "#{later}"})

    for overrides <- [%{"expires_at" => "#{later}"}, %{"not_before" => "#{later - 700}"}] do
      assert %{issuance_error: :invalid_request} = issue.(Map.merge(issuance, overrides))
    end
  end

  test "a null not_before is refused" do
    [_, _, {input, issue, _, params}] = operations()
    params = Map.put(params, "not_before", nil)

    assert {:error, changeset} = input.cast_params(params)
    assert Keyword.has_key?(changeset.errors, :not_before)
    assert %{issuance_error: :invalid_request} = issue.(params)
  end

  test "what is inside capabilities is left to the core to judge" do
    %{alice: alice} = registered()

    for capabilities <- [["x"], [1]] do
      params = issuance_params(alice.did, %{"capabilities" => capabilities})

      assert %{issuance_error: :malformed_token} = Tokens.issue_root_token(params)
    end
  end

  test "params refused by the input leave the struct empty" do
    [{_, authorize, _, request}, {_, revoke, _, revocation}, {_, issue, _, issuance}] =
      operations()

    assert %{token: nil, requested_resource: nil} =
             authorize.(%{request | "requested_resource" => "a\0b"})

    assert %{jti: nil} = revoke.(%{revocation | "revocation_reason" => "a\0b"})
    assert %{audience_did: nil} = issue.(%{issuance | "audience_did" => "a\0b"})
  end
end
