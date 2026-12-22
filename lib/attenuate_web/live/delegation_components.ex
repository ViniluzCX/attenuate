defmodule AttenuateWeb.DelegationComponents do
  @moduledoc """
  One link of a delegation on screen. What comes from a token is written by
  whoever signed it: it is only ever interpolated, which escapes it, and long
  values are cut.
  """

  use AttenuateWeb, :html

  alias Attenuate.Tokens.DelegationNode

  @max_shown_characters 120

  attr :node, DelegationNode, required: true
  attr :failed?, :boolean, default: false
  attr :id, :string, default: nil

  def delegation_link(assigns) do
    ~H"""
    <article class={["link", @failed? && "failed"]} id={@id || "link-#{@node.jti}"}>
      <header>
        <strong>{link_role(@node.parent_jti)}</strong>
        <code><.token_value value={@node.jti} /></code>
        <span :if={@failed?} class="badge denied">{dgettext("dashboard", "Failed link")}</span>
        <span :if={@node.revocation != :not_revoked} class="badge denied">
          {revocation_label(@node.revocation)}
        </span>
      </header>
      <dl>
        <dt>{dgettext("dashboard", "Issuer")}</dt>
        <dd><.participant did={@node.issuer_did} display_name={@node.issuer_name} /></dd>
        <dt>{dgettext("dashboard", "Audience")}</dt>
        <dd><.participant did={@node.audience_did} display_name={@node.audience_name} /></dd>
        <dt>{dgettext("dashboard", "Capabilities")}</dt>
        <dd :for={capability <- @node.capabilities} class="capability">
          <code><.token_value value={capability["can"]} /></code>
          <code><.token_value value={capability["with"]} /></code>
          <ul>
            <li :for={caveat <- Map.get(capability, "caveats", [])}>
              <code>
                <.token_value value={caveat["field"]} />
                <.token_value value={caveat["op"]} />
                <.token_value value={Jason.encode!(caveat["value"])} />
              </code>
            </li>
          </ul>
        </dd>
        <%= if @node.not_before do %>
          <dt>{dgettext("dashboard", "Valid from (UTC)")}</dt>
          <dd>{unix_time(@node.not_before)}</dd>
        <% end %>
        <dt>{dgettext("dashboard", "Expires (UTC)")}</dt>
        <dd>{unix_time(@node.expires_at)}</dd>
      </dl>
    </article>
    """
  end

  attr :did, :string, required: true
  attr :display_name, :string, default: nil

  defp participant(assigns) do
    ~H"""
    <span :if={@display_name}>{@display_name}</span>
    <code><.token_value value={@did} /></code>
    """
  end

  attr :value, :string, required: true

  # The full value stays on the page, behind the cut one.
  defp token_value(assigns) do
    assigns = assign(assigns, long?: String.length(assigns.value) > @max_shown_characters)

    ~H"""
    <details :if={@long?} class="long-value">
      <summary>{String.slice(@value, 0, shown_characters())}…</summary>
      <span>{@value}</span>
    </details>
    <span :if={not @long?}>{@value}</span>
    """
  end

  defp shown_characters, do: @max_shown_characters

  defp link_role(nil), do: dgettext("dashboard", "Root")
  defp link_role(_parent_jti), do: dgettext("dashboard", "Delegated")

  defp revocation_label(:revoked), do: dgettext("dashboard", "Revoked")

  defp revocation_label(:revoked_by_ancestor),
    do: dgettext("dashboard", "Revoked by a link above")

  defp revocation_label(:unknown), do: dgettext("dashboard", "Revocation unknown")

  # A link that was denied may carry a time no calendar holds: shown as it is.
  defp unix_time(seconds) do
    case DateTime.from_unix(seconds) do
      {:ok, time} -> Calendar.strftime(time, "%Y-%m-%d %H:%M:%S")
      {:error, _} -> Integer.to_string(seconds)
    end
  end
end
