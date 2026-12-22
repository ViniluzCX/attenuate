defmodule AttenuateWeb.AuthorizationController do
  use AttenuateWeb, :controller

  alias Attenuate.Authorization

  @unavailable [:revocation_store_unavailable, :trusted_issuers_unavailable, :audit_unavailable]

  def verify(conn, params) do
    params
    |> Map.put("token", bearer_token(conn))
    |> Authorization.authorize_request()
    |> respond(conn)
  end

  # Without the header the token is empty, which verification denies.
  defp bearer_token(conn) do
    case get_req_header(conn, "authorization") do
      ["Bearer " <> token] -> token
      _ -> ""
    end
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
