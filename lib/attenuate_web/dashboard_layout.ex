defmodule AttenuateWeb.DashboardLayout do
  @moduledoc "The HTML document around the dashboard and what every screen shows."

  use AttenuateWeb, :html

  alias AttenuateWeb.DashboardLocale

  def root(assigns) do
    ~H"""
    <!DOCTYPE html>
    <html lang={html_language()}>
      <head>
        <meta charset="utf-8" />
        <meta name="viewport" content="width=device-width, initial-scale=1" />
        <meta name="csrf-token" content={get_csrf_token()} />
        <title>{dgettext("dashboard", "Attenuate dashboard")}</title>
        <link rel="stylesheet" href="/assets/dashboard.css" />
        <script defer src="/assets/phoenix/phoenix.min.js">
        </script>
        <script defer src="/assets/phoenix_live_view/phoenix_live_view.min.js">
        </script>
        <script defer src="/assets/dashboard.js">
        </script>
      </head>
      <body>
        <main>{@inner_content}</main>
      </body>
    </html>
    """
  end

  def app(assigns) do
    ~H"""
    <nav class="languages" aria-label={dgettext("dashboard", "Language")}>
      <a
        :for={locale <- DashboardLocale.locales()}
        id={"language-#{locale}"}
        href={~p"/dashboard/locale/#{locale}?#{[return_to: @current_path]}"}
        aria-current={locale == current_locale() && "true"}
      >
        {language_name(locale)}
      </a>
    </nav>
    {@inner_content}
    """
  end

  defp current_locale, do: Gettext.get_locale(AttenuateWeb.Gettext)

  # "pt_BR" is "pt-BR" in HTML.
  defp html_language, do: String.replace(current_locale(), "_", "-")

  # A language is named in itself, whatever the one on screen: not translated.
  defp language_name("en"), do: "English"
  defp language_name("pt_BR"), do: "Português"
end
