// If you want to use Phoenix channels, run `mix help phx.gen.channel`
// to get started and then uncomment the line below.
// import "./user_socket.js"

// You can include dependencies in two ways.
//
// The simplest option is to put them in assets/vendor and
// import them using relative paths:
//
//     import "../vendor/some-package.js"
//
// Alternatively, you can `npm install some-package --prefix assets` and import
// them using a path starting with the package name:
//
//     import "some-package"
//

// Include phoenix_html to handle method=PUT/DELETE in forms and buttons.
import "phoenix_html"
// Establish Phoenix Socket and LiveView configuration.
import {Socket} from "phoenix"
import {LiveSocket} from "phoenix_live_view"
import topbar from "../vendor/topbar"
import "./row_actions"

let csrfToken = document.querySelector("meta[name='csrf-token']").getAttribute("content")
let liveSocket = new LiveSocket("/live", Socket, {params: {_csrf_token: csrfToken}})

// Show progress bar on live navigation and form submits
const interactiveColor = getComputedStyle(document.body).getPropertyValue("--progress-color")
topbar.config({barColors: {0: interactiveColor.trim()}})
window.addEventListener("phx:page-loading-start", _info => topbar.show(300))
window.addEventListener("phx:page-loading-stop", _info => topbar.hide())

// connect if there are any LiveViews on the page
liveSocket.connect()

// expose liveSocket on window for web console debug logs and latency simulation:
// >> liveSocket.enableDebug()
// >> liveSocket.enableLatencySim(1000)  // enabled for duration of browser session
// >> liveSocket.disableLatencySim()
window.liveSocket = liveSocket

for (const tabs of document.querySelectorAll("[data-resource-tabs]")) {
  const active = tabs.querySelector('[aria-current="page"]')
  if (!active) continue

  const bar = tabs.getBoundingClientRect()
  const tab = active.getBoundingClientRect()
  if (tab.left < bar.left) tabs.scrollLeft += tab.left - bar.left
  if (tab.right > bar.right) tabs.scrollLeft += tab.right - bar.right
}

for (const toggle of document.querySelectorAll("[data-listing-search-toggle]")) {
  const form = document.getElementById(toggle.getAttribute("aria-controls"))
  const input = form.querySelector("input[type=search]")

  function setSearchExpanded(expanded) {
    toggle.setAttribute("aria-expanded", String(expanded))
    form.toggleAttribute("data-collapsed", !expanded)
    if (expanded) input.focus()
    else toggle.focus()
  }

  form.setAttribute("data-collapsed", "")
  toggle.parentElement.hidden = false

  toggle.addEventListener("click", () => {
    setSearchExpanded(toggle.getAttribute("aria-expanded") !== "true")
  })

  form.addEventListener("keydown", (event) => {
    if (event.key !== "Escape" || !toggle.getClientRects().length) return

    event.preventDefault()
    setSearchExpanded(false)
  })
}

document.addEventListener("click", (event) => {
  const toggle = event.target.closest("button[data-table-expand]")
  if (toggle) {
    setRowExpanded(toggle, toggle.getAttribute("aria-expanded") !== "true")
    return
  }

  const control = event.target.closest("button[data-table-details]")
  if (control) {
    const table = document.getElementById(control.getAttribute("aria-controls"))
    const expanded = control.dataset.tableDetails === "open"

    for (const toggle of table.querySelectorAll("button[data-table-expand]")) {
      setRowExpanded(toggle, expanded)
    }
  }
})

function setRowExpanded(toggle, expanded) {
  const details = document.getElementById(toggle.getAttribute("aria-controls"))
  details.hidden = !expanded
  toggle.setAttribute("aria-expanded", String(expanded))
}

document.addEventListener("input", (event) => {
  if (!event.target.matches("[data-group-picker] input[type=search]")) return

  const query = event.target.value.trim().replace(/\s+/g, " ").toLocaleLowerCase()
  const form = event.target.form

  for (const booking of form.querySelectorAll("tbody tr")) {
    const fields = booking.querySelectorAll("[data-group-search-text]")
    const matches = Array.from(fields).some((field) =>
      field.textContent.replace(/\s+/g, " ").toLocaleLowerCase().includes(query)
    )
    booking.hidden = !matches
  }
})
