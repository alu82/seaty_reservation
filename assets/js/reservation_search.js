import {bindSearchInput, searchableRows, filterRows} from "./search_filter"

const search = document.getElementById("reservation-search")
if (search) initializeReservationSearch(search)

function initializeReservationSearch(input) {
  const panel = document.getElementById("reservation-search-panel")
  const toggle = document.querySelector("[data-reservation-search-toggle]")
  const resultCount = document.querySelector("#reservation-result-count [aria-live]")
  const detailsControls = document.getElementById("reservation-details-controls")
  const table = document.getElementById("reservations")
  const tableRegion = table?.closest("[data-listing-table]")
  const empty = document.getElementById("reservation-search-empty")
  const scopeEmpty = document.getElementById("reservation-scope-empty")
  const todoQuery = document.querySelector("#reservation-todo-filter input[name=q]")
  const rows = searchableRows(table?.tBodies ?? [])

  // Edit, follow-up, and cancel targets carry the list filters back through their redirects.
  const navigationTargets = Array.from(document.querySelectorAll(
    'nav[data-resource-tabs] a[href], #reservations a[href^="/reservations?"], ' +
    '#reservations a[href*="from_list=1"], #reservations form[action*="from_list=1"], ' +
    '#reservations button[data-to*="from_list=1"]'
  ), (element) => {
    const attribute = element.hasAttribute("href") ? "href" :
      element.hasAttribute("action") ? "action" : "data-to"
    return {element, attribute}
  })

  function applyQuery(query) {
    const count = filterRows(rows, query)
    const countLabel = count === 1 ? "1 reservation" : `${count} reservations`
    if (resultCount.textContent.trim() !== countLabel) resultCount.textContent = countLabel
    if (tableRegion) tableRegion.hidden = count === 0
    if (detailsControls) detailsControls.hidden = count === 0
    empty.hidden = query === "" || count > 0
    if (scopeEmpty) scopeEmpty.hidden = !empty.hidden
    todoQuery.value = query
    todoQuery.disabled = query === ""

    for (const {element, attribute} of navigationTargets) {
      const url = new URL(element.getAttribute(attribute), window.location.href)
      if (updateQuery(url, query)) element.setAttribute(attribute, url.pathname + url.search + url.hash)
    }
  }

  function restoreQuery() {
    input.value = new URL(window.location.href).searchParams.get("q")?.trim() ?? ""
    refreshSearch()
  }

  const refreshSearch = bindSearchInput(input, (query) => {
    const url = new URL(window.location.href)
    if (updateQuery(url, query)) history.replaceState(history.state, "", url)
    applyQuery(query)
  })

  function setExpanded(expanded) {
    toggle.setAttribute("aria-expanded", String(expanded))
    panel.classList.toggle("max-sm:hidden", !expanded)
    if (expanded) input.focus()
    else toggle.focus()
  }

  restoreQuery()
  panel.hidden = false
  panel.classList.add("max-sm:hidden")
  toggle.parentElement.hidden = false
  toggle.addEventListener("click", () => setExpanded(toggle.getAttribute("aria-expanded") !== "true"))
  panel.addEventListener("keydown", (event) => {
    if (event.key !== "Escape" || !toggle.getClientRects().length) return

    event.preventDefault()
    setExpanded(false)
  })

  window.addEventListener("popstate", restoreQuery)
  window.addEventListener("pageshow", (event) => {
    if (event.persisted) restoreQuery()
  })
}

function updateQuery(url, query) {
  if ((url.searchParams.get("q") ?? "") === query) return false

  if (query === "") url.searchParams.delete("q")
  else url.searchParams.set("q", query)
  return true
}
