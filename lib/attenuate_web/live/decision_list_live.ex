defmodule AttenuateWeb.DecisionListLive do
  @moduledoc """
  The recorded decisions, newest first. The first page reloads when a decision
  is recorded, at most once per cooldown. The other pages only say so, not to
  move under the reader.
  """

  use AttenuateWeb, :live_view

  import AttenuateWeb.DecisionLabels

  alias Attenuate.Authorization

  @filter_params ["result", "older_than", "newer_than"]

  @impl true
  def mount(_params, _session, socket),
    do: {:ok, socket |> subscribe_when_connected() |> assign_no_cooldown()}

  @impl true
  def handle_params(params, _uri, socket) do
    {:noreply,
     socket |> assign_filter_params(params) |> load_page() |> leave_the_last_newer_page()}
  end

  @impl true
  def handle_info(:authorization_decision_recorded, socket),
    do: {:noreply, show_new_decision(socket)}

  def handle_info(:cooldown_over, socket),
    do: {:noreply, socket |> end_cooldown() |> reload_if_pending()}

  defp subscribe_when_connected(socket) do
    if connected?(socket), do: Authorization.subscribe_to_decisions()
    socket
  end

  defp assign_no_cooldown(socket),
    do: assign(socket, cooling_down?: false, reload_pending?: false)

  defp assign_filter_params(socket, params),
    do: assign(socket, params: Map.take(params, @filter_params), new_decisions?: false)

  defp end_cooldown(socket), do: assign(socket, cooling_down?: false)

  defp show_new_decision(socket),
    do: show_new_decision(socket, first_page?(socket.assigns.params))

  defp show_new_decision(socket, false), do: assign(socket, new_decisions?: true)

  defp show_new_decision(%{assigns: %{cooling_down?: true}} = socket, true),
    do: assign(socket, reload_pending?: true)

  defp show_new_decision(socket, true), do: reload_and_cool_down(socket)

  defp reload_if_pending(%{assigns: %{reload_pending?: true}} = socket),
    do: show_new_decision(assign(socket, reload_pending?: false))

  defp reload_if_pending(socket), do: socket

  defp reload_and_cool_down(socket) do
    cooldown = Application.get_env(:attenuate, :dashboard_refresh_cooldown_ms, 1000)
    Process.send_after(self(), :cooldown_over, cooldown)

    socket |> load_page() |> assign(cooling_down?: true)
  end

  defp load_page(socket),
    do: assign(socket, page: Authorization.list_decisions(socket.assigns.params))

  # Going back to the newest decisions lands on the first page, which is live.
  defp leave_the_last_newer_page(
         %{assigns: %{params: %{"newer_than" => _}, page: %{has_newer?: false}}} = socket
       ),
       do: push_patch(socket, to: list_path(Map.take(socket.assigns.params, ["result"])))

  defp leave_the_last_newer_page(socket), do: socket

  defp first_page?(params),
    do: not Map.has_key?(params, "older_than") and not Map.has_key?(params, "newer_than")

  defp list_path(params), do: ~p"/dashboard/decisions?#{params}"

  # The newest decision of an empty page is unknown: go to the first one.
  defp newer_path(params, [newest | _]),
    do: list_path(params |> Map.take(["result"]) |> Map.put("newer_than", newest.id))

  defp newer_path(params, []), do: list_path(Map.take(params, ["result"]))

  defp older_path(params, decisions),
    do:
      list_path(params |> Map.take(["result"]) |> Map.put("older_than", List.last(decisions).id))

  @impl true
  def render(assigns) do
    ~H"""
    <h1>{dgettext("dashboard", "Authorization decisions")}</h1>

    <nav class="filters">
      <.filter_link params={@params}>{dgettext("dashboard", "All")}</.filter_link>
      <.filter_link params={@params} result="accepted">
        {dgettext("dashboard", "Accepted only")}
      </.filter_link>
      <.filter_link params={@params} result="denied">
        {dgettext("dashboard", "Denied only")}
      </.filter_link>
    </nav>

    <p :if={@new_decisions?} class="notice" id="new-decisions">
      {dgettext("dashboard", "There are new decisions.")}
      <.link patch={list_path(Map.take(@params, ["result"]))}>
        {dgettext("dashboard", "Show the newest")}
      </.link>
    </p>

    <p :if={@page.decisions == []} id="no-decisions">
      {dgettext("dashboard", "No decisions to show.")}
    </p>

    <table :if={@page.decisions != []}>
      <thead>
        <tr>
          <th>{dgettext("dashboard", "Date (UTC)")}</th>
          <th>{dgettext("dashboard", "Result")}</th>
          <th>{dgettext("dashboard", "Denial reason")}</th>
          <th>{dgettext("dashboard", "Resource")}</th>
          <th>{dgettext("dashboard", "Action")}</th>
          <th></th>
        </tr>
      </thead>
      <tbody>
        <tr :for={decision <- @page.decisions} id={"decision-#{decision.id}"}>
          <td>{recorded_at(decision.inserted_at)}</td>
          <td class={decision.authorization_result}>
            {result_label(decision.authorization_result)}
          </td>
          <td>{decision.denial_reason && denial_reason_label(decision.denial_reason)}</td>
          <td>{decision.requested_resource}</td>
          <td>{decision.requested_action}</td>
          <td>
            <.link navigate={~p"/dashboard/decisions/#{decision.id}"}>
              {dgettext("dashboard", "View")}
            </.link>
          </td>
        </tr>
      </tbody>
    </table>

    <nav class="pages">
      <.link :if={@page.has_newer?} id="newer" patch={newer_path(@params, @page.decisions)}>
        {dgettext("dashboard", "Newer")}
      </.link>
      <.link
        :if={@page.has_older? and @page.decisions != []}
        id="older"
        patch={older_path(@params, @page.decisions)}
      >
        {dgettext("dashboard", "Older")}
      </.link>
    </nav>
    """
  end

  attr :params, :map, required: true
  attr :result, :string, default: nil
  slot :inner_block, required: true

  # A new filter starts at the first page.
  defp filter_link(assigns) do
    ~H"""
    <.link
      id={"filter-#{@result || "all"}"}
      patch={list_path(if @result, do: %{"result" => @result}, else: %{})}
      aria-current={@params["result"] == @result && "page"}
    >
      {render_slot(@inner_block)}
    </.link>
    """
  end
end
