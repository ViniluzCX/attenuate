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

  @type decision ::
          {:accepted, capability()}
          | {:denied, denial_reason :: atom(), failed_link_index :: non_neg_integer() | nil}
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
  Verifies `token` against `request`, in the order of section 9.2 of
  `spec/token-format.md`. `verification_time` is in Unix seconds.
  """
  @spec verify_chain(binary(), request(), [String.t()], [String.t()], integer()) :: decision()
  def verify_chain(_token, _request, _trusted_root_issuers, _revoked_jtis, _verification_time),
    do: :erlang.nif_error(:nif_not_loaded)
end
