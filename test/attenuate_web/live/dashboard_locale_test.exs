defmodule AttenuateWeb.DashboardLocaleTest do
  # Not async: decisions are announced to every subscriber.
  use AttenuateWeb.ConnCase, async: false

  import Attenuate.DecisionFixtures
  import Phoenix.LiveViewTest

  alias Attenuate.Authorization.DecisionBroadcast

  setup %{conn: conn} do
    %{conn: with_dashboard_credentials(conn)}
  end

  defp switch_to(conn, locale, return_to \\ "/dashboard/decisions") do
    get(conn, ~p"/dashboard/locale/#{locale}?#{[return_to: return_to]}")
  end

  # The credentials do not stay on an accepted request.
  defp next_request(conn), do: conn |> recycle() |> with_dashboard_credentials()

  test "switches the screens to Portuguese and back", %{conn: conn} do
    denied = denied_decision()

    conn = switch_to(conn, "pt_BR")
    assert redirected_to(conn) == "/dashboard/decisions"

    {:ok, view, html} = conn |> next_request() |> live(~p"/dashboard/decisions")
    assert html =~ ~s(lang="pt-BR")
    assert html =~ "Decisões de autorização"
    assert has_element?(view, "#decision-#{denied.id}", "Caveat não atendido")
    assert has_element?(view, "#language-pt_BR[aria-current]")

    # Rendered by the LiveView process, after the mount.
    new = decision()
    DecisionBroadcast.announce()
    assert has_element?(view, "#decision-#{new.id}", "Aceita")

    {:ok, view, _html} = live(next_request(conn), ~p"/dashboard/decisions/#{denied.id}")
    assert has_element?(view, "#denial", "Elo 1 (delegado)")

    conn = conn |> next_request() |> switch_to("en")
    {:ok, _view, html} = conn |> next_request() |> live(~p"/dashboard/decisions")
    assert html =~ "Authorization decisions"
  end

  test "the language links come back to the screen on display", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/dashboard/decisions")
    view |> element("#filter-denied") |> render_click()

    expected =
      ~p"/dashboard/locale/pt_BR?#{[return_to: "/dashboard/decisions?result=denied"]}"

    assert has_element?(view, ~s(#language-pt_BR[href="#{expected}"]))
  end

  test "an unknown language is ignored", %{conn: conn} do
    conn = switch_to(conn, "fr")

    assert get_session(conn, "dashboard_locale") == nil
  end

  test "goes back to paths of the dashboard", %{conn: conn} do
    for path <- ["/dashboard", "/dashboard/decisions/1", "/dashboard?result=denied"] do
      assert conn |> next_request() |> switch_to("en", path) |> redirected_to() == path
    end
  end

  test "refuses to go anywhere else", %{conn: conn} do
    for path <- [
          "//evil.com",
          "/dashboardx",
          "https://evil.com",
          "/dashboard\\..",
          "/dashboard//evil.com",
          "/dashboard/\r\nx",
          "/api/root-tokens",
          ""
        ] do
      redirected = conn |> next_request() |> switch_to("en", path) |> redirected_to()

      assert redirected == "/dashboard/decisions", inspect(path)
    end
  end

  test "goes to the decisions without a usable return path", %{conn: conn} do
    for query <- ["", "?return_to[]=/dashboard"] do
      conn = get(next_request(conn), "/dashboard/locale/en" <> query)

      assert redirected_to(conn) == "/dashboard/decisions"
    end
  end

  test "choosing a language needs the credentials" do
    conn = get(build_conn(), ~p"/dashboard/locale/pt_BR")

    assert conn.status == 401
  end

  test "every message has a Portuguese translation" do
    messages = fn file -> Expo.PO.parse_file!("priv/gettext/" <> file).messages end
    msgids = fn list -> list |> Enum.map(&IO.iodata_to_binary(&1.msgid)) |> Enum.sort() end

    translated = messages.("pt_BR/LC_MESSAGES/dashboard.po")

    assert msgids.(translated) == msgids.(messages.("dashboard.pot"))
    assert Enum.all?(translated, &(IO.iodata_to_binary(&1.msgstr) != ""))
  end
end
