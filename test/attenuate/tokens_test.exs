defmodule Attenuate.TokensTest do
  # Not async: the issuer of the configured key is shared by every test.
  use Attenuate.DataCase, async: false

  import Attenuate.AuthorizationFixtures, only: [stop_postgres: 0]
  import Attenuate.IssuanceFixtures

  alias Attenuate.Identities.IdentitySigningKey
  alias Attenuate.Tokens
  alias Attenuate.Tokens.IssuedRootToken
  alias Attenuate.{Native, TestTokens}

  @moduletag :capture_log

  setup do
    registered()
  end

  defp issue(context, overrides \\ %{}),
    do: Tokens.issue_root_token(issuance_params(context.alice.did, overrides))

  defp max_ttl, do: Application.fetch_env!(:attenuate, :root_token_max_ttl_seconds)

  defp issued, do: Repo.all(IssuedRootToken)

  defp assert_refused(issuance, issuance_error) do
    assert %{issuance_error: ^issuance_error, halted?: true, token: nil} = issuance
    assert issued() == []
  end

  test "signs a token the verifier accepts and records it", context do
    issuance = issue(context)

    assert %{halted?: false, issuance_error: nil} = issuance

    assert {:accepted, %{can: "transfer"}} =
             Native.verify_chain(
               issuance.token,
               %{
                 with: "pix://accounts/123",
                 can: "transfer",
                 context: %{"amount_cents" => 1}
               },
               [context.issuer.did],
               [],
               System.os_time(:second)
             )

    assert [record] = issued()
    assert record.jti == issuance.jti
    assert record.issuer_id == context.issuer.id
    assert record.audience_id == context.audience.id
    assert record.capabilities == [capability()]
    assert {record.nbf, record.exp} == {issuance.not_before, issuance.expires_at}
  end

  test "a validity of exactly the maximum is accepted", context do
    now = System.os_time(:second)

    assert %{halted?: false} =
             issue(context, %{"not_before" => now, "expires_at" => now + max_ttl()})
  end

  test "refuses a validity above the maximum", context do
    now = System.os_time(:second)

    context
    |> issue(%{"not_before" => now, "expires_at" => now + max_ttl() + 1})
    |> assert_refused(:invalid_request)

    # Without not_before, it is counted from now.
    context
    |> issue(%{"expires_at" => now + max_ttl() + 60})
    |> assert_refused(:invalid_request)
  end

  test "the maximum is configurable", context do
    previous = max_ttl()
    Application.put_env(:attenuate, :root_token_max_ttl_seconds, 60)
    on_exit(fn -> Application.put_env(:attenuate, :root_token_max_ttl_seconds, previous) end)

    context |> issue() |> assert_refused(:invalid_request)
  end

  test "refuses an expires_at in the past", context do
    now = System.os_time(:second)

    context
    |> issue(%{"not_before" => now - 120, "expires_at" => now - 60})
    |> assert_refused(:invalid_request)

    context |> issue(%{"expires_at" => now}) |> assert_refused(:invalid_request)
  end

  test "refuses an expires_at not after not_before", context do
    later = System.os_time(:second) + 3600

    for not_before <- [later, later + 1] do
      context
      |> issue(%{"not_before" => not_before, "expires_at" => later})
      |> assert_refused(:invalid_request)
    end
  end

  test "refuses params that are not an issuance", context do
    valid = issuance_params(context.alice.did)

    for invalid <- [
          Map.delete(valid, "capabilities"),
          %{valid | "capabilities" => %{}},
          %{valid | "expires_at" => "tomorrow"},
          Map.put(valid, "not_before", nil),
          %{valid | "audience_did" => "a\0b"}
        ] do
      invalid |> Tokens.issue_root_token() |> assert_refused(:invalid_request)
    end
  end

  test "refuses capabilities the verifier would reject", context do
    with_caveat = fn caveat -> %{"capabilities" => [%{capability() | "caveats" => [caveat]}]} end
    caveat = %{"field" => "amount_cents", "op" => "lte", "value" => 1}

    for {overrides, issuance_error} <- [
          {%{"capabilities" => []}, :malformed_token},
          {with_caveat.(%{caveat | "value" => 1.5}), :malformed_token},
          {with_caveat.(%{caveat | "op" => "matches"}), :unknown_operator},
          {with_caveat.(%{caveat | "value" => "1"}), :malformed_caveat}
        ] do
      context |> issue(overrides) |> assert_refused(issuance_error)
    end
  end

  test "refuses an audience that is not registered" do
    TestTokens.key().did
    |> issuance_params()
    |> Tokens.issue_root_token()
    |> assert_refused(:unknown_audience)
  end

  test "refuses when the key's identity is not registered", context do
    Repo.delete!(context.issuer)

    context |> issue() |> assert_refused(:issuer_unavailable)
  end

  test "refuses when the issuer's key is revoked", context do
    "did:key:" <> fragment = context.issuer.did

    Repo.insert!(%IdentitySigningKey{
      identity_id: context.issuer.id,
      kid: context.issuer.did <> "#" <> fragment,
      public_key: :binary.copy(<<1>>, 32),
      key_status: :revoked
    })

    context |> issue() |> assert_refused(:issuer_unavailable)
  end

  test "hands out no token with Postgres down", context do
    stop_postgres()

    assert %{issuance_error: :store_unavailable, token: nil} = issue(context)
  end

  test "the NIF rejects a key that does not have 32 bytes" do
    assert Native.signing_key_did(<<1, 2, 3>>) == {:error, :invalid_argument}
    assert Native.issue_root(<<1>>, %{}) == {:error, :invalid_argument}
  end
end
