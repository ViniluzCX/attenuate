defmodule Attenuate.Authorization do
  @moduledoc """
  Decides whether a chain of capability tokens authorizes a request, and records
  the decision.

  Besides the `denial_reason`s of `spec/token-format.md`, a request can be denied
  for reasons outside the token:

    * `:invalid_request`: the params are not a request. Not recorded.
    * `:revocation_store_unavailable`: neither Redis nor Postgres can tell which
      links are revoked.
    * `:trusted_issuers_unavailable`: the trusted issuers cannot be read.
    * `:audit_unavailable`: the request was accepted, but the decision could not
      be recorded.
    * `:verification_failed`: the NIF returned an error.

  Every one of them denies.
  """

  alias Attenuate.Authorization.{AuthorizeRequest, Request}

  @doc """
  Runs the pipeline over `params`, a map with string keys: `"token"`,
  `"requested_resource"`, `"requested_action"` and `"request_context"`.
  """
  @spec authorize_request(map()) :: Request.t()
  defdelegate authorize_request(params), to: AuthorizeRequest, as: :call
end
