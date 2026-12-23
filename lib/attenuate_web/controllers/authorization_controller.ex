defmodule AttenuateWeb.AuthorizationController do
  use AttenuateWeb, :controller

  alias Attenuate.Authorization

  plug AttenuateWeb.Plugs.PutBearerTokenInParams

  @unavailable [:revocation_store_unavailable, :trusted_issuers_unavailable, :audit_unavailable]

  def verify(conn, params) do
    params
    |> Authorization.authorize_request()
    |> respond(conn)
  end

  defp respond(%{authorization_result: :accepted} = request, conn) do
    json(conn, %{
      authorization_result: :accepted,
      granted_capability: request.granted_capability
    })
  end

  defp respond(request, conn) do
    conn
    |> put_status(status_of(request.denial_reason))
    |> json(%{
      authorization_result: :denied,
      denial_reason: request.denial_reason,
      failed_link_index: request.failed_link_index
    })
  end

  defp status_of(:invalid_request), do: :bad_request
  defp status_of(:verification_failed), do: :internal_server_error
  defp status_of(reason) when reason in @unavailable, do: :service_unavailable
  defp status_of(_reason), do: :forbidden
end
