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
import "./reservation_search"
import {bindSearchInput, searchableRows, filterRows} from "./search_filter"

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

    for (const toggle of table.querySelectorAll("tbody:not([hidden]) button[data-table-expand]")) {
      setRowExpanded(toggle, expanded)
    }
  }
})

function setRowExpanded(toggle, expanded) {
  const details = document.getElementById(toggle.getAttribute("aria-controls"))
  details.hidden = !expanded
  toggle.setAttribute("aria-expanded", String(expanded))
}

const availableReservations = document.querySelector("[data-group-available]")
const groupSearch = availableReservations?.querySelector("[data-group-search]")
if (groupSearch) {
  const input = groupSearch.querySelector("#group-search")
  const status = groupSearch.querySelector("[data-group-search-status]")
  const region = availableReservations.querySelector("[data-listing-table]")
  const empty = availableReservations.querySelector("[data-group-search-empty]")
  const rows = searchableRows(region.querySelectorAll("tbody > tr"))

  const refreshSearch = bindSearchInput(input, (query) => {
    const count = filterRows(rows, query)
    region.hidden = count === 0
    empty.hidden = count !== 0

    const label = count === 1 ? "1 reservation" : `${count} reservations`
    if (status.textContent !== label) status.textContent = label
  })

  input.addEventListener("keydown", (event) => {
    if (event.key === "Enter" && !event.isComposing) event.preventDefault()
  })
  groupSearch.hidden = false
  refreshSearch()
}
