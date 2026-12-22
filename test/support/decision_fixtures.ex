defmodule Attenuate.DecisionFixtures do
  @moduledoc "Recorded decisions, inserted directly."

  alias Attenuate.Authorization.AuthorizationDecision
  alias Attenuate.Repo

  def decision(attributes \\ []) do
    %AuthorizationDecision{
      chain_hash: String.duplicate("a", 64),
      leaf_jti: "AAAAAAAAAAAAAAAAAAAAAA",
      requested_resource: "pix://accounts/123",
      requested_action: "transfer",
      request_context: %{"amount_cents" => 15_000},
      authorization_result: :accepted
    }
    |> struct!(attributes)
    |> Repo.insert!()
  end

  def denied_decision(attributes \\ []) do
    [authorization_result: :denied, denial_reason: "caveat_not_satisfied", failed_link_index: 1]
    |> Keyword.merge(attributes)
    |> decision()
  end

  @doc "`count` decisions, returned oldest first."
  def decisions(count) do
    for number <- 1..count do
      # Ids of the same millisecond are in no particular order.
      Process.sleep(2)
      decision(requested_resource: "res://#{number}/")
    end
  end

  def with_dashboard_credentials(conn) do
    header =
      Plug.BasicAuth.encode_basic_auth(
        Application.fetch_env!(:attenuate, :dashboard_username),
        Application.fetch_env!(:attenuate, :dashboard_password)
      )

    Plug.Conn.put_req_header(conn, "authorization", header)
  end
end
