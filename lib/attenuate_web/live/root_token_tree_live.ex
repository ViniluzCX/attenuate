defmodule AttenuateWeb.RootTokenTreeLive do
  @moduledoc "Who delegated to whom, from one root token down."

  use AttenuateWeb, :live_view

  import AttenuateWeb.DelegationComponents

  alias Attenuate.Tokens

  @impl true
  def mount(%{"jti" => jti}, _session, socket),
    do: {:ok, assign_tree(socket, Tokens.delegation_tree(jti))}

  defp assign_tree(socket, nil), do: assign(socket, tree: nil)

  # The nodes are unique and each comes after its parent, so following the
  # children from the root ends.
  defp assign_tree(socket, tree) do
    [root | delegated] = tree.nodes

    assign(socket,
      tree: tree,
      root: root,
      children: Enum.group_by(delegated, & &1.parent_jti)
    )
  end

  @impl true
  def render(%{tree: nil} = assigns) do
    ~H"""
    <.back_link />
    <h1>{dgettext("dashboard", "Root token not found")}</h1>
    """
  end

  def render(assigns) do
    ~H"""
    <.back_link />
    <h1>{dgettext("dashboard", "Delegation tree")}</h1>
    <p class="notice">
      {dgettext(
        "dashboard",
        "Every link observed in a request, including ones the server denied, such as one that widens its parent."
      )}
    </p>
    <p :if={@tree.truncated?} class="notice" id="tree-truncated">
      {dgettext("dashboard", "There are more links than shown here.")}
    </p>
    <ul class="tree">
      <.branch node={@root} children={@children} />
    </ul>
    """
  end

  attr :node, :any, required: true
  attr :children, :map, required: true

  defp branch(assigns) do
    ~H"""
    <li id={"branch-#{@node.jti}"}>
      <.delegation_link node={@node} />
      <ul :if={@children[@node.jti]}>
        <.branch :for={child <- @children[@node.jti]} node={child} children={@children} />
      </ul>
    </li>
    """
  end

  defp back_link(assigns) do
    ~H"""
    <p>
      <.link navigate={~p"/dashboard/decisions"}>{dgettext("dashboard", "Back to decisions")}</.link>
    </p>
    """
  end
end
