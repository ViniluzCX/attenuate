defmodule AttenuateWeb.DecisionDetailLive do
  @moduledoc "Everything recorded about one decision."

  use AttenuateWeb, :live_view

  import AttenuateWeb.DecisionLabels

  alias Attenuate.Authorization

  # A decision never changes, so there is nothing to subscribe to.
  @impl true
  def mount(%{"id" => id}, _session, socket),
    do: {:ok, assign(socket, decision: Authorization.decision(id))}

  @impl true
  def render(%{decision: nil} = assigns) do
    ~H"""
    <.back_link />
    <h1>{dgettext("dashboard", "Decision not found")}</h1>
    """
  end

  def render(assigns) do
    ~H"""
    <.back_link />
    <h1 class={@decision.authorization_result}>{title(@decision.authorization_result)}</h1>

    <section :if={@decision.authorization_result == :denied} class="denial" id="denial">
      <p>
        <strong>{dgettext("dashboard", "Denial reason")}:</strong>
        {denial_reason_label(@decision.denial_reason)}
        <code>{@decision.denial_reason}</code>
      </p>
      <p>
        <strong>{dgettext("dashboard", "Failed link")}:</strong>
        {failed_link_label(@decision.failed_link_index)}
      </p>
    </section>

    <dl>
      <dt>{dgettext("dashboard", "Date (UTC)")}</dt>
      <dd>{recorded_at(@decision.inserted_at)}</dd>
      <dt>{dgettext("dashboard", "Resource")}</dt>
      <dd>{@decision.requested_resource}</dd>
      <dt>{dgettext("dashboard", "Action")}</dt>
      <dd>{@decision.requested_action}</dd>
      <dt>{dgettext("dashboard", "Leaf token id (jti)")}</dt>
      <dd><code>{@decision.leaf_jti || "—"}</code></dd>
      <dt>{dgettext("dashboard", "Chain hash")}</dt>
      <dd><code>{@decision.chain_hash}</code></dd>
    </dl>

    <h2>{dgettext("dashboard", "Request context")}</h2>
    <pre id="request-context">{Jason.encode!(@decision.request_context, pretty: true)}</pre>
    """
  end

  defp title(:accepted), do: dgettext("dashboard", "Accepted decision")
  defp title(:denied), do: dgettext("dashboard", "Denied decision")

  defp back_link(assigns) do
    ~H"""
    <p>
      <.link navigate={~p"/dashboard/decisions"}>{dgettext("dashboard", "Back to decisions")}</.link>
    </p>
    """
  end
end
