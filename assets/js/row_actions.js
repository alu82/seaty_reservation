const menuSelector = "[data-row-actions]"
const triggerSelector = "[data-row-actions-trigger]"
const itemSelector = "[role=menuitem]"
const viewportPadding = 8
const triggerGap = 4
let openMenu = null

function menuTrigger(menu) {
  return document.getElementById(`${menu.id}-trigger`)
}

function positionMenu(menu) {
  const trigger = menuTrigger(menu)
  if (!trigger) return false

  const anchor = trigger.getBoundingClientRect()
  const region = trigger.closest("[data-listing-table]")?.getBoundingClientRect()
  const {clientWidth, clientHeight} = document.documentElement
  const leftEdge = Math.max(0, region?.left ?? 0)
  const rightEdge = Math.min(clientWidth, region?.right ?? clientWidth)

  if (anchor.right <= leftEdge || anchor.left >= rightEdge ||
      anchor.bottom <= 0 || anchor.top >= clientHeight) {
    menu.hidePopover()
    return false
  }

  const below = clientHeight - anchor.bottom - triggerGap - viewportPadding
  const above = anchor.top - triggerGap - viewportPadding
  const naturalHeight = menu.scrollHeight + menu.offsetHeight - menu.clientHeight
  const openBelow = naturalHeight <= below || below >= above
  menu.style.maxHeight = `${Math.max(0, openBelow ? below : above)}px`

  const left = Math.min(anchor.right - menu.offsetWidth, clientWidth - menu.offsetWidth - viewportPadding)
  const top = openBelow ? anchor.bottom + triggerGap : anchor.top - triggerGap - menu.offsetHeight
  menu.style.left = `${Math.max(viewportPadding, left)}px`
  menu.style.top = `${top}px`
  menu.dataset.positioned = ""
  return true
}

function closeMenu(menu) {
  menu.hidePopover()
  menuTrigger(menu).focus({preventScroll: true})
}

document.addEventListener("beforetoggle", (event) => {
  const menu = event.target
  if (!menu.matches(menuSelector)) return

  const opening = event.newState === "open"
  menuTrigger(menu).setAttribute("aria-expanded", String(opening))

  if (!opening) {
    delete menu.dataset.positioned
    if (openMenu === menu) openMenu = null
  }
}, true)

document.addEventListener("toggle", (event) => {
  const menu = event.target
  if (!menu.matches(menuSelector) || event.newState !== "open" || !positionMenu(menu)) return

  openMenu = menu
  if (!menu.contains(document.activeElement)) menu.querySelector(itemSelector).focus()
}, true)

document.addEventListener("click", (event) => {
  const menu = event.target.closest(itemSelector)?.closest(menuSelector)
  if (menu) closeMenu(menu)
})

document.addEventListener("keydown", (event) => {
  const trigger = event.target.closest(triggerSelector)
  const {key} = event

  if (trigger && (key === "ArrowDown" || key === "ArrowUp")) {
    const menu = document.getElementById(trigger.getAttribute("popovertarget"))
    if (!menu.showPopover) return

    event.preventDefault()
    if (!menu.matches(":popover-open")) trigger.click()
    if (!positionMenu(menu)) return

    const items = menu.querySelectorAll(itemSelector)
    items[key === "ArrowUp" ? items.length - 1 : 0].focus()
    return
  }

  const menu = event.target.closest(menuSelector)
  if (!menu) return

  if (key === "Escape" || key === "Tab") {
    if (key === "Escape") event.preventDefault()
    closeMenu(menu)
    return
  }

  const items = Array.from(menu.querySelectorAll(itemSelector))
  const index = items.indexOf(document.activeElement)
  let next

  switch (key) {
    case "ArrowDown":
      next = (index + 1) % items.length
      break
    case "ArrowUp":
      next = (index + items.length - 1) % items.length
      break
    case "Home":
      next = 0
      break
    case "End":
      next = items.length - 1
      break
    default:
      return
  }

  event.preventDefault()
  items[next].focus()
})

document.addEventListener("scroll", (event) => {
  if (openMenu && !openMenu.contains(event.target)) positionMenu(openMenu)
}, true)

window.addEventListener("resize", () => {
  if (openMenu) positionMenu(openMenu)
})
