defmodule AttenuateWeb.RootTokenController do
  use AttenuateWeb, :controller

  alias Attenuate.Tokens

  def create(conn, params) do
    params
    |> Tokens.issue_root_token()
    |> respond(conn)
  end

  defp respond(%{issuance_error: nil} = issuance, conn) do
    conn
    |> put_status(:created)
    |> json(%{
      token: issuance.token,
      jti: issuance.jti,
      issuer_did: issuance.issuer.did,
      audience_did: issuance.audience_did,
      not_before: issuance.not_before,
      expires_at: issuance.expires_at
    })
  end

  defp respond(issuance, conn) do
    conn
    |> put_status(status_of(issuance.issuance_error))
    |> json(%{issuance_error: issuance.issuance_error})
  end

  defp status_of(:invalid_request), do: :bad_request
  defp status_of(:signing_failed), do: :internal_server_error

  defp status_of(error) when error in [:issuer_unavailable, :store_unavailable],
    do: :service_unavailable

  defp status_of(_error), do: :unprocessable_entity
end
