export function bindSearchInput(input, onQuery) {
  const clear = input.parentElement.querySelector("[data-search-clear]")

  function refresh() {
    clear.hidden = input.value === ""
    onQuery(input.value.trim())
  }

  input.addEventListener("input", refresh)
  clear.querySelector("button").addEventListener("click", () => {
    input.value = ""
    refresh()
    input.focus()
  })

  return refresh
}

export function searchableRows(elements) {
  return Array.from(elements, (row) => ({
    row,
    fields: Array.from(row.querySelectorAll("[data-reservation-search-field]"), (field) =>
      field.textContent.toLowerCase()
    )
  }))
}

export function filterRows(rows, query) {
  const needle = query.toLowerCase()
  let count = 0

  for (const {row, fields} of rows) {
    const matches = needle === "" || fields.some((field) => field.includes(needle))
    row.hidden = !matches
    if (matches) count++
  }

  return count
}
