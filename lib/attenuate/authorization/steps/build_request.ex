defmodule Attenuate.Authorization.Steps.BuildRequest do
  @moduledoc "Turns the params into a `Request`, with the server's clock."

  alias Attenuate.Authorization.{Input, Request}

  @spec call(map()) :: Request.t()
  def call(params) do
    params
    |> cast_request_params()
    |> build_request()
  end

  defp cast_request_params(params), do: Input.cast_params(params)

  defp build_request({:ok, input}) do
    %Request{
      token: input.token,
      requested_resource: input.requested_resource,
      requested_action: input.requested_action,
      request_context: input.request_context,
      verification_time: System.os_time(:second),
      chain_hash: Base.encode16(:crypto.hash(:sha256, input.token), case: :lower)
    }
  end

  defp build_request({:error, _invalid}), do: Request.deny(%Request{}, :invalid_request)
end
