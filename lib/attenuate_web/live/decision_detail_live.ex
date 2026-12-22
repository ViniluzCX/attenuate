defmodule AttenuateWeb.DecisionDetailLive do
  @moduledoc "Everything recorded about one decision."

  use AttenuateWeb, :live_view

  import AttenuateWeb.DecisionLabels
  import AttenuateWeb.DelegationComponents

  alias Attenuate.{Authorization, Tokens}

  # A decision never changes, so there is nothing to subscribe to.
  @impl true
  def mount(%{"id" => id}, _session, socket) do
    decision = Authorization.decision(id)

    {:ok, assign(socket, decision: decision, chain: load_chain(decision))}
  end

  # `nil` when the chain cannot be shown: the `jti` of a token that was not
  # authenticated says nothing about which links it holds.
  defp load_chain(nil), do: nil

  defp load_chain(%{verified_chain: [_ | _] = verified_chain}),
    do: Tokens.recorded_delegation_chain(verified_chain)

  # Decisions recorded before the chain was kept.
  defp load_chain(%{leaf_jti: nil}), do: nil

  defp load_chain(decision) do
    case Authorization.chain_authenticated?(decision) do
      true -> Tokens.delegation_chain(decision.leaf_jti)
      false -> nil
    end
  end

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

    <h2>{dgettext("dashboard", "Delegation chain")}</h2>
    <.chain chain={@chain} failed_link_index={@decision.failed_link_index} />

    <h2>{dgettext("dashboard", "Request context")}</h2>
    <pre id="request-context">{Jason.encode!(@decision.request_context, pretty: true)}</pre>
    """
  end

  attr :chain, :any, required: true
  attr :failed_link_index, :integer, required: true

  defp chain(%{chain: nil} = assigns) do
    ~H"""
    <p id="chain-not-verified">
      {dgettext("dashboard", "The chain of this decision was not verified, so it is not shown.")}
    </p>
    """
  end

  defp chain(%{chain: %{source: :rebuilt, nodes: []}} = assigns) do
    ~H"""
    <p id="chain-not-recorded">{dgettext("dashboard", "No link of this chain was recorded.")}</p>
    """
  end

  defp chain(assigns) do
    ~H"""
    <p :if={@chain.source == :rebuilt} class="notice" id="chain-rebuilt">
      {dgettext(
        "dashboard",
        "This chain was rebuilt from the observed links and may differ from the one presented."
      )}
    </p>
    <p class="notice">
      {dgettext(
        "dashboard",
        "Revocations are the current ones, which may be later than the decision."
      )}
    </p>
    <p :if={@chain.source == :rebuilt and not @chain.complete?} class="notice" id="chain-incomplete">
      {dgettext(
        "dashboard",
        "Some links of this chain were not recorded, so the failed link is not marked."
      )}
    </p>
    <p
      :if={@chain.source == :recorded and not @chain.complete?}
      class="notice"
      id="chain-without-root"
    >
      {dgettext("dashboard", "The root token of this chain was not issued here, so it is not shown.")}
    </p>
    <p :if={@chain.complete?}>
      <.link id="full-tree" navigate={~p"/dashboard/root-tokens/#{hd(@chain.nodes).jti}"}>
        {dgettext("dashboard", "View the full tree")}
      </.link>
    </p>
    <ol class="chain">
      <li :for={{node, dom_id, position} <- positioned_links(@chain)}>
        <.delegation_link
          node={node}
          id={dom_id}
          failed?={position != nil and position == @failed_link_index}
        />
      </li>
    </ol>
    """
  end

  # A signer may repeat a `jti` within a chain, and ids on a page are unique.
  defp positioned_links(chain) do
    chain.nodes
    |> Enum.with_index()
    |> Enum.map_reduce(MapSet.new(), fn {node, index}, seen ->
      dom_id =
        case MapSet.member?(seen, node.jti) do
          true -> "link-#{node.jti}-#{index}"
          false -> "link-#{node.jti}"
        end

      position = chain.first_position && chain.first_position + index

      {{node, dom_id, position}, MapSet.put(seen, node.jti)}
    end)
    |> elem(0)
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
