defmodule Attenuate.Native do
  @moduledoc """
  The verification function of the `attenuate_core` crate, run on a dirty CPU
  scheduler. It is pure: it reads no database, cache or clock.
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
  Verifies `token` against `request`, in the order of section 9.2 of
  `spec/token-format.md`. `verification_time` is in Unix seconds.
  """
  @spec verify_chain(binary(), request(), [String.t()], [String.t()], integer()) :: decision()
  def verify_chain(_token, _request, _trusted_root_issuers, _revoked_jtis, _verification_time),
    do: :erlang.nif_error(:nif_not_loaded)
end
