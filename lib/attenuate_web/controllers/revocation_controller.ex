defmodule AttenuateWeb.RevocationController do
  use AttenuateWeb, :controller

  alias Attenuate.Revocations

  def create(conn, params) do
    params
    |> Revocations.revoke()
    |> respond(conn)
  end

  defp respond(%{revocation_error: nil} = revocation, conn) do
    conn
    |> put_status(if revocation.already_revoked?, do: :ok, else: :created)
    |> json(%{
      jti: revocation.revoked_link.jti,
      inserted_at: revocation.revoked_link.inserted_at
    })
  end

  defp respond(revocation, conn) do
    conn
    |> put_status(status_of(revocation.revocation_error))
    |> json(%{revocation_error: revocation.revocation_error})
  end

  defp status_of(:invalid_request), do: :bad_request
  defp status_of(:store_unavailable), do: :service_unavailable
  defp status_of(_error), do: :unprocessable_entity
end
