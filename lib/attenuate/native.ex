defmodule Attenuate.Native do
  @moduledoc """
  Functions of the `attenuate_core` crate, run on a dirty CPU scheduler. They are
  pure: they read no database, cache or clock.
  """

  use Rustler, otp_app: :attenuate, crate: "attenuate_nif"

  @typedoc "What is being asked for. `context` has string keys."
  @type request :: %{
          with: String.t(),
          can: String.t(),
          context: %{optional(String.t()) => term()}
        }

  @type capability :: %{with: String.t(), can: String.t(), caveats: [map()]}

  @typedoc "A link below the root, whose signature was verified."
  @type delegation_link :: %{
          jti: String.t(),
          parent_jti: String.t(),
          issuer_did: String.t(),
          audience_did: String.t(),
          capabilities: [capability()],
          exp: integer()
        }

  @type decision ::
          {:accepted, capability(), [delegation_link()]}
          | {:denied, denial_reason :: atom(), failed_link_index :: non_neg_integer() | nil,
             [delegation_link()]}
          | {:error, :invalid_argument | :internal_failure}

  @doc """
  The `jti` of each link of `token`, from the root to the leaf. An unreadable
  token gives `{:ok, []}`.

  **These values are not trusted**: no signature is checked. Use them only to look
  up revocation before `verify_chain/5`, never to identify or authorize anyone.
  """
  @spec chain_link_ids(binary()) ::
          {:ok, [String.t()]} | {:error, :invalid_argument | :internal_failure}
  def chain_link_ids(_token), do: :erlang.nif_error(:nif_not_loaded)

  @doc """
  The `did:key` of the Ed25519 key with this 32 byte seed.
  """
  @spec signing_key_did(<<_::256>>) ::
          {:ok, String.t()} | {:error, :invalid_argument | :internal_failure}
  def signing_key_did(_signing_seed), do: :erlang.nif_error(:nif_not_loaded)

  @doc """
  Signs a root token with the key of `signing_seed`. A grant the verifier would
  reject gives `{:denied, denial_reason}`.
  """
  @spec issue_root(<<_::256>>, %{
          audience: String.t(),
          capabilities_json: String.t(),
          not_before: integer(),
          expires_at: integer()
        }) ::
          {:ok, String.t()}
          | {:denied, denial_reason :: atom()}
          | {:error, :invalid_argument | :internal_failure}
  def issue_root(_signing_seed, _grant), do: :erlang.nif_error(:nif_not_loaded)

  @doc """
  Verifies `token` against `request`, in the order of section 9.2 of
  `spec/token-format.md`. `verification_time` is in Unix seconds.

  The delegation links come from the root down, and only once the chain is
  authentic: every signature valid, a trusted root and each issuer the audience
  of its parent. A denial for a later reason still returns them.
  """
  @spec verify_chain(binary(), request(), [String.t()], [String.t()], integer()) :: decision()
  def verify_chain(_token, _request, _trusted_root_issuers, _revoked_jtis, _verification_time),
    do: :erlang.nif_error(:nif_not_loaded)
end
