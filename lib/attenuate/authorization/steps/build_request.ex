defmodule Attenuate.Authorization.Steps.BuildRequest do
  @moduledoc "Turns the params into a `Request`, with the server's clock."

  alias Attenuate.Authorization.Request
  alias Attenuate.Storable

  @spec call(map()) :: Request.t()
  def call(
        %{
          "token" => token,
          "requested_resource" => resource,
          "requested_action" => action,
          "request_context" => context
        } = params
      )
      when is_binary(token) and is_binary(resource) and is_binary(action) and is_map(context) do
    request = %Request{
      token: token,
      requested_resource: resource,
      requested_action: action,
      request_context: context,
      verification_time: System.os_time(:second),
      chain_hash: Base.encode16(:crypto.hash(:sha256, token), case: :lower)
    }

    params
    |> Map.take(["requested_resource", "requested_action", "request_context"])
    |> Storable.storable?()
    |> case do
      true -> request
      false -> Request.halt(request, :invalid_request)
    end
  end

  def call(_params), do: Request.halt(%Request{}, :invalid_request)
end
