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
    params
    |> build_request_from_params()
    |> deny_unstorable_request()
  end

  def call(_params), do: Request.deny(%Request{}, :invalid_request)

  defp build_request_from_params(%{"token" => token} = params) do
    %Request{
      token: token,
      requested_resource: params["requested_resource"],
      requested_action: params["requested_action"],
      request_context: params["request_context"],
      verification_time: System.os_time(:second),
      chain_hash: Base.encode16(:crypto.hash(:sha256, token), case: :lower)
    }
  end

  # What is audited must fit in Postgres.
  defp deny_unstorable_request(request) do
    [request.requested_resource, request.requested_action, request.request_context]
    |> Storable.storable?()
    |> case do
      true -> request
      false -> Request.deny(request, :invalid_request)
    end
  end
end
