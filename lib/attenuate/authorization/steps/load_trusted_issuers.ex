defmodule Attenuate.Authorization.Steps.LoadTrustedIssuers do
  @moduledoc "Loads the DIDs accepted as the issuer of a root token."

  alias Attenuate.Authorization.Request
  alias Attenuate.Identities

  require Logger

  @spec call(Request.t()) :: Request.t()
  def call(%Request{denial_reason: nil} = request), do: load_trusted_issuers(request)
  def call(request), do: request

  # A failure does not deny yet: the revocation step still has to run, so that an
  # outage of both stores is reported as such.
  defp load_trusted_issuers(request) do
    %{request | trusted_root_issuers: Identities.trusted_root_issuer_dids()}
  rescue
    error in [DBConnection.ConnectionError, Postgrex.Error] ->
      Logger.error("trusted issuers unavailable: #{Exception.message(error)}")
      %{request | trusted_root_issuers: nil}
  end
end
