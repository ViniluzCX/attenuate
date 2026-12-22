defmodule Attenuate.Tokens.IssuerSigningSeed do
  @moduledoc "The private key of the server's issuer, from the configuration."

  @spec call() :: <<_::256>>
  def call, do: Application.fetch_env!(:attenuate, :issuer_signing_seed)
end
