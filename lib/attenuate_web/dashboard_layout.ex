defmodule AttenuateWeb.DashboardLayout do
  @moduledoc "The HTML document around the dashboard."

  use AttenuateWeb, :html

  def root(assigns) do
    ~H"""
    <!DOCTYPE html>
    <html lang={Gettext.get_locale(AttenuateWeb.Gettext)}>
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
end
