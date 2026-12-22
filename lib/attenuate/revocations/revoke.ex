defmodule Attenuate.Revocations.Revoke do
  @moduledoc "Revokes a link from the params of a request."

  alias Attenuate.Revocations.Revocation
  alias Attenuate.Revocations.Steps

  @spec call(map()) :: Revocation.t()
  def call(params) do
    params
    |> Steps.BuildRevocation.call()
    |> Steps.LoadRevoker.call()
    |> Steps.LoadExpiry.call()
    |> Steps.StoreRevocation.call()
  end
end
