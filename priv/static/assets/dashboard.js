// Connects the LiveViews of the dashboard. `Phoenix` and `LiveView` come from
// the scripts loaded before this one.
const csrfToken = document.querySelector("meta[name='csrf-token']").getAttribute("content")
const liveSocket = new LiveView.LiveSocket("/live", Phoenix.Socket, {
  params: {_csrf_token: csrfToken}
})

liveSocket.connect()
