# SeatyReservation Design System

## 1. Document Status

The application-wide UI consistency migration is complete. This document describes the implemented conventions for staff, authentication, and guest reservation pages. Update it when shared components or conventions change.

## 2. Design Principles

SeatyReservation is a functional theatre reservation management application for Südtiroler Volksbühne München.

The interface prioritizes:

- Clarity and consistency
- Information density
- Efficient administrative workflows
- Accessibility
- Responsive layouts
- Minimal visual distraction

Preserve the existing visual identity. The interface should feel lightweight, professional, and utilitarian rather than decorative.

Use existing Phoenix components, Tailwind CSS, and frontend dependencies.

The design system establishes consistency without requiring identical layouts or functionality across different resources.

## 3. Application Structure

### Primary Resources

The administrative interface is organized around three primary resources:

- **Productions:** Theatre plays that are performed.
- **Events:** Individual performances of a production. A production can have multiple events. Each event belongs to exactly one production.
- **Reservations:** Seat reservations for an individual event.

### Supporting Resources and Workflows

Seating groups organize multiple active reservations belonging to the same event. They are managed within the reservation workflow rather than treated as an independent primary resource.

Waiting lists and seat allocations are supporting event-related workflows.

Preserve the resource relationships and domain rules defined in `AGENTS.md`.

### Resource Navigation

Respect existing resource relationships when designing navigation and contextual actions.

- Productions provide access to their associated events where supported.
- Events provide access to their associated reservations and existing waiting-list and allocation workflows.
- Reservations provide access to their details and associated seating groups.
- Contextual navigation should preserve the relevant resource scope where supported by existing functionality.

Production detail pages are the primary location for production-wide analytics and reporting. Production, event, and reservation listings remain focused on operational workflows. Do not introduce a separate Reports resource, dashboard, or global navigation item.

Do not introduce new routes or workflows solely to implement visual mockups.

### Listing Consistency

All three primary resource listings must follow the same design conventions:

- Consistent page headers.
- One visually dominant creation action.
- Shared table styling.
- Consistent entity links.
- Consistent row-level actions.
- Consistent typography and spacing.
- Consistent parent resource selection.
- Resource-specific information and controls where appropriate.

Seating groups use the same listing conventions but remain a subordinate section within the reservation workflow.

## 4. Color Palette

### Brand and Interactive Colors

| Token | Value | Usage |
|---|---|---|
| `primary` | `#1B4048` | Existing theatre header, primary actions |
| `primary-hover` | `#133239` | Primary action hover |
| `interactive` | `#286875` | Links, active tabs, interactive icons, focus outlines |
| `interactive-hover` | `#1B4048` | Interactive element hover |
| `selected` | `#EAF2F3` | Selected filters, highlighted rows |

### Neutral Colors

| Token | Value | Usage |
|---|---|---|
| `surface` | `#FFFFFF` | Page background |
| `surface-muted` | `#F8FAFC` | Toolbars, expanded details |
| `surface-hover` | `#F1F5F9` | Row and component hover |
| `border` | `#E2E8F0` | Decorative borders and dividers |
| `border-strong` | `#7D899B` | Visible input and control boundaries |
| `text` | `#1F2937` | Primary text |
| `text-secondary` | `#475569` | Secondary information |
| `text-muted` | `#5B6B81` | Labels, placeholders, and supplementary information |

### Semantic Colors

| Token | Value | Usage |
|---|---|---|
| `success` | `#157A39` | Positive and successful states |
| `success-surface` | `#F0FDF4` | Success backgrounds |
| `warning` | `#995A07` | Warnings, limited capacity |
| `warning-surface` | `#FEFCE8` | Warning backgrounds |
| `danger` | `#B91C1C` | Errors, destructive actions |
| `danger-surface` | `#FEF2F2` | Error backgrounds |

### Color Rules

- Use semantic tokens rather than hardcoded colors in templates.
- Preserve the existing brand color. Adjust the proposed primary token if necessary to match the actual branding.
- Use semantic colors only when they communicate a meaningful state.
- Do not use warning or success colors for decoration.
- Do not use black as the default primary button background.
- Ensure sufficient contrast according to WCAG AA.
- Adjust token values where necessary to satisfy accessibility requirements.

The colors are defined in `assets/tailwind.config.js`. Use the usual Tailwind prefixes, for example `bg-primary`, `text-text-muted`, `border-border-strong`, and `hover:bg-primary-hover`.

The darker muted text, success, and warning shades achieve at least 4.77:1 against the neutral and selected surfaces. Each status foreground also exceeds 4.5:1 on its matching status surface. The control border achieves at least 3.12:1, and the interactive focus outline achieves at least 5.55:1, on the neutral and selected surfaces. Use the decorative border for separators where the boundary does not identify a control. [WCAG 2.2 contrast minimum](https://www.w3.org/TR/WCAG22/#contrast-minimum) · [WCAG 2.2 non-text contrast](https://www.w3.org/TR/WCAG22/#non-text-contrast)

## 5. Typography

Use the application's existing sans-serif font family consistently.

| Element | Font size | Font weight |
|---|---|---|
| Page title | 24 px | 600 |
| Section title | 18–20 px | 600 |
| Body text | 14 px | 400 |
| Table content | 14 px | 400 |
| Table header | 13 px | 500 |
| Button label | 14 px | 500 |
| Entity link | 14 px | 500 |
| Secondary text | 13 px | 400 |
| Supplementary label | 12 px | 500 |

Use Tailwind's existing `font-sans`, `text-xs`, `text-sm`, `text-lg`, `text-xl`, and `text-2xl` utilities, with `text-compact` for the 13 px size. Use `font-normal`, `font-medium`, and `font-semibold` for weights 400, 500, and 600. Editable text fields and selects retain 16 px below the `sm` breakpoint.

Use tabular numerals for numeric values where appropriate, particularly seat counts, priorities, and occupancy figures.

Use sentence case for headings, labels, buttons, and navigation items.

Examples:

- Productions
- New production
- Events
- New event
- Reservations
- New reservation
- Seating groups
- Create seating group
- Expand all
- Waiting list

Avoid unnecessary uppercase text and excessive use of bold typography.

## 6. Spacing and Dimensions

Use a spacing scale based on increments of 4 px.

| Token | Value |
|---|---|
| `space-1` | 4 px |
| `space-2` | 8 px |
| `space-3` | 12 px |
| `space-4` | 16 px |
| `space-6` | 24 px |
| `space-8` | 32 px |
| `space-12` | 48 px |

### Standard Dimensions

| Element | Value |
|---|---|
| Desktop page padding | 24–32 px |
| Mobile page padding | 16 px |
| Header-to-content spacing | 32 px |
| Major section spacing | 32 px |
| Related component spacing | 8–16 px |
| Standard control height | 36 px |
| Compact control height | 32 px |
| Touch target | Prefer 44 px on touch devices |
| Table row minimum height | 48 px |
| Standard border radius | 6 px |
| Container border radius | 8 px |
| Standard border width | 1 px |
| Standard inline icon size | 16 px |
| Standalone action icon | 18–20 px |

Prefer existing Tailwind spacing utilities over custom CSS values where equivalent.

Use Tailwind's default spacing scale for padding, margins, and gaps. Use `rounded-md` for controls, `rounded-lg` for containers, and `border` for the standard border width. Tailwind 3.3 exposes the control and row minimum heights through `min-h-control`, `min-h-control-compact`, `min-h-control-touch`, and `min-h-table-row`, derived from spacing steps 9, 8, 11, and 12. Apply the row minimum to row content. Use `h-4 w-4` for inline icons and `h-5 w-5` for standalone action icons.

Avoid excessive vertical whitespace. Related controls and information should be visually grouped.

## 7. Buttons and Actions

### Primary

Used for the main action of a page or form.

Appearance:

- Solid primary-colored background
- White text
- Medium font weight
- Standard control height
- Visible hover and focus states

Examples:

- New production
- New event
- New reservation
- Save changes

Generally use only one visually dominant primary action per page.

### Secondary

Used for additional actions that should remain clearly visible.

Appearance:

- White or transparent background
- Neutral or subtle brand-colored border
- Primary or neutral text
- Subtle hover background

Examples:

- Create seating group
- Cancel
- Additional page-level actions

### Tertiary / Ghost

Used for contextual actions and utility controls.

Appearance:

- Transparent background
- No visible border by default
- Neutral or interactive text and icons
- Subtle hover background

Examples:

- Edit
- Expand all
- Collapse all
- Clear search
- Open contextual menu

### Destructive

Used for irreversible or destructive operations.

Appearance:

- Destructive-colored text for contextual actions
- Solid destructive-colored background for final destructive confirmations
- Clearly distinguishable from ordinary actions

Examples:

- Delete production
- Delete event
- Delete reservation

Preserve all existing confirmation requirements and authorization checks.

### General Rules

- Use icons alongside text where they improve recognition.
- Avoid redundant icons.
- Use icon-only buttons for recognizable, frequently repeated utility actions.
- Provide accessible names and tooltips for icon-only buttons.
- Provide consistent hover, focus, active, loading, and disabled states.
- Do not use primary buttons for navigation, filters, or status indicators.
- Do not give unrelated actions equal visual prominence.
- Only display actions the current user is authorized to perform.

`CoreComponents.button/1` defaults to `:primary` and also supports `:secondary`, `:tertiary`, `:destructive`, and `:destructive_solid`. Use the solid destructive variant on a dedicated review or confirmation action. Use `button_classes/2` when a Phoenix link or a native disclosure needs the same control styling. Server actions outside a form can use the button's `action` and `method` attributes with Phoenix HTML's existing `data-confirm` behavior.

Use the `:compact` size for table and toolbar actions and the `:icon` size for standalone Heroicons. Give icon-only controls an accessible name and a tooltip using `aria-label` and `title`. Use 16 px Heroicons beside text and 20 px Heroicons on standalone controls.

## 8. Links

### Entity Links

Used to navigate to individual records.

Examples:

- Production names
- Event dates or identifiers
- Reservation codes
- Seating group names

Appearance:

- Interactive color
- Medium font weight
- Underline on hover
- Visible keyboard focus indicator

Entity links must remain recognizable as interactive elements.

Where color contrast alone does not sufficiently distinguish links from surrounding text, use a persistent underline or another suitable non-color indicator.

### Entity tag links

Use `CoreComponents.entity_tag_link/1` for compact metadata and associated resource references, such as a seating group inside reservation flags. Apply the border, background, and padding to the native link so the entire tag is clickable. Use medium-weight 13 px interactive text without an underline, a transparent resting surface, a brand-tinted border, and a pointer cursor. Hover and press apply the selected surface and a stronger border to the whole tag. Keyboard focus uses the shared outline around the tag. On coarse pointers, the compact tag has a minimum width of 44 px and a minimum height of 32 px. In expandable listings, activating an entity tag follows its destination and the disclosure button controls expansion.

### Inline Links

Links within prose or explanatory text should be underlined by default.

### Navigation Links

Navigation links use styling appropriate to their navigation component.

Active navigation items must be clearly distinguishable without relying exclusively on color.

### General Rules

- Use links for navigation and buttons for actions.
- Do not use bold text alone to indicate that an element is clickable.
- Do not use inconsistent link styling across resources.
- Navigation links may use button styling where appropriate without changing their underlying semantics.

Use `link_classes/1` with `:entity`, `:inline`, or `:navigation` on Phoenix links. Entity and inline links use an underline at rest. Navigation links use an underline on hover and on the current page or section, as exposed by `aria-current`.

## 9. Global Navigation and Application Header

Preserve the existing application header and global navigation structure.

The existing global navigation is:

- Productions
- Events
- Reservations
- Settings
- Logout

### Requirements

- Keep the existing theatre logo unchanged.
- Keep the petrol-colored branded header.
- Keep the global navigation above the branded header.
- Preserve existing navigation items, their order, and authorization-based visibility.
- Preserve existing routes and navigation behavior.
- Do not introduce a sidebar.
- Do not relocate navigation into the branded header.
- Do not introduce additional primary navigation items.
- Do not introduce independent navigation items for seating groups, waiting lists, or allocations.

The global navigation is a named landmark above the branded header. At the `md` breakpoint the links are visible inline. On smaller screens the same links appear in a native disclosure with full-width touch targets. Seating group pages mark Reservations as current. Waiting lists and allocations sit within Events.

Typography, spacing, link styling, hover states, and active navigation indicators may be harmonized with the design system.

If a visual mockup depicts a different header or navigation structure, disregard that portion of the mockup.

## 10. Page Layout

Administrative pages should follow a consistent structure:

1. Global navigation
2. Branded application header
3. Page header
4. Parent resource selector, if applicable
5. Listing toolbar, if required
6. Main content
7. Additional sections, if required

### Page Header

Contains:

- Page title aligned left
- Optional short description
- Primary action aligned right

Examples:

- Productions — New production
- Events — New event
- Reservations — New reservation

Use concise page titles without redundant wording such as "Listing".

Use `CoreComponents.page_header/1` for the page's `h1`. Place supporting context in the `:subtitle` slot and existing page actions in `:actions`. The header normally leaves 32 px before the selector or content. The compact header leaves 16 px and keeps the title and action on the same line where space permits. Selectors, toolbars, and results use 16 px between adjacent elements.

### Section Header

Contains:

- Section title aligned left
- Optional secondary action aligned right

Example:

- Seating groups — Create seating group

Use `CoreComponents.section_header/1` for `h2` headings. Pass an `id` when a section references the heading with `aria-labelledby`. Leave 32 px between major sections and 16 px between a section heading and its content. Header actions align to the right from the `sm` breakpoint and stack below the heading on smaller screens.

### Content Containers

Use the available page width for administrative listings and forms.

Text-heavy detail pages may use a narrower container where appropriate.

Avoid unnecessary nested containers, cards, borders, and shadows.

Use consistent horizontal alignment between page headers, resource selectors, toolbars, and content.

The main area uses 16 px padding on mobile, 24 px from `sm`, and 32 px from `lg`. Staff listings and forms use the `max-w-7xl` shell. Narrow staff detail pages can use a left-aligned `max-w-2xl` container. Authentication forms use a centered `max-w-sm` container and guest reservation pages use a centered `max-w-2xl` shell. These pages use the same page header and compact form and detail components. Detail lists stack their labels above values below `sm`.

## 11. Parent Resource Selectors

Use horizontal resource tabs consistently across administrative listing pages.

Parent resource selectors allow users to filter a listing by its parent resource.

| Listing | Parent resource selector |
|---|---|
| Productions | None |
| Events | Production tabs |
| Reservations | Event tabs |

Do not use different selection patterns for productions and events.

### Production Tabs

Used on the event listing.

Display:

- All productions
- Individual production names

Example:

`All productions | Production A | Production B`

Selecting a production filters the event listing to that production.

### Event Tabs

Used on the reservation listing.

Display:

- All events
- Event code, date, and time for individual events

Example:

`All events | A · 20.11.2027 20:00 | B · 21.11.2027 20:00`

Selecting an event filters the reservation listing to that event.

When reservations from multiple productions are displayed, ensure that event labels remain unambiguous. Include production context where necessary.

### Inactive Tabs

- Transparent background
- Neutral text
- Subtle hover state
- No individual button borders

### Active Tabs

- Primary or interactive text color
- Medium or semibold font weight
- Brand-colored bottom border
- No solid primary-colored background

### Layout

- Display resource tabs below the page header and above listing-specific controls.
- Align tabs consistently with the page content.
- Use a subtle divider beneath the tab bar.
- Do not style tabs as primary action buttons.
- Use one shared visual pattern for production and event tabs.

### Responsive Behavior

- Allow horizontal scrolling when tabs exceed the available viewport width.
- Preserve access to every selectable resource.
- Ensure that the active tab remains visible.
- Keep the same tab-based interaction pattern on desktop, tablet, and mobile.

Do not independently replace production or event tabs with dropdowns.

Any future alternative selector pattern must be an explicit design decision applied consistently across resource listings.

### Implementation

Use `CoreComponents.resource_tabs/1` for both selectors. Pass the destination and current state for each item. Event tabs show production names on a second line when the selector includes multiple productions. If the displayed event labels still coincide, include the event ID.

Preserve existing URL state, filtering behavior, authorization, and resource relationships.

Use appropriate navigation semantics for URL-based navigation and tab semantics for actual in-page tab panels.

For URL-based navigation, expose the current selection appropriately, such as through `aria-current`.

If a required parent resource filter does not exist yet, implement it as a scoped extension using conventional Phoenix patterns. Do not introduce unrelated routes or business logic.

## 12. Filters, Search, and Listing Toolbars

Parent resource selection and listing-specific filtering are distinct interactions.

Parent resource selectors belong in the resource tab bar. Search, filters, and utility controls belong in the listing toolbar.

### Filter Controls

Filters must be visually distinct from primary actions.

Unselected filter:

- Neutral or transparent background
- Subtle border
- Neutral text

Selected filter:

- Selected surface background
- Interactive-colored text
- Clear selected-state indicator

Example:

`To do (2)`

Preserve existing filter semantics and counts.

Use accessible selected or pressed states where appropriate.

Use the shared `:filter` variant for bordered filters. `aria-pressed="true"` or `aria-current="page"` applies the selected surface, interactive text and border, and an underline. The reservation To do filter uses a GET form that carries the current event and search query.

### Search Input

Search inputs should include:

- Search icon
- Descriptive placeholder
- Clear action when a value is present
- Visible focus state
- Accessible label

For listings that already render the entire search scope, filter loaded rows on input and keep the query in the URL without making a request. Use `CoreComponents.search_input/1` for the labeled input and clear button. Use server-side search when the browser has only part of the searchable data.

### Listing Toolbar

Recommended arrangement:

1. Search input
2. Filter controls
3. Utility controls
4. Result count

Use a single horizontal row on desktop where practical.

Use `CoreComponents.listing_toolbar/1` to place the search form, filters and utilities, and secondary result text in this order. Align the controls with the tabs and listing on the page surface with no enclosing border or tint.

Allow controls to wrap on smaller screens.

Align the result count to the right where sufficient space is available.

Display result counts as secondary text.

Example:

`24 reservations`

Do not add a toolbar to a listing that does not require one.

### Utility Controls

Use compact tertiary controls for listing-specific operations.

Examples:

- Expand all
- Collapse all
- Clear filters

Use recognizable icons with accessible names and explanatory tooltips.

Do not use primary action styling for utility controls.

## 13. Tables and Listings

Tables are the preferred desktop representation for structured administrative records.

Use consistent table styling across productions, events, reservations, seating groups, and other administrative listings.

### Table Headers

- Secondary text color
- Medium font weight
- Consistent alignment
- Subtle divider
- Optional muted surface background

Display column headings once per table rather than repeating them for every record.

### Table Rows

- Minimum height of approximately 48 px
- Subtle horizontal dividers
- Consistent horizontal padding
- Restrained hover state
- No unnecessary alternating row colors
- No individual row shadows

Use highlighting only when it communicates a meaningful state.

### Column Alignment

- Text: left-aligned
- Dates: left-aligned
- Numeric values: right-aligned
- Status indicators: consistently aligned within their column
- Actions: right-aligned

Align column headers with their corresponding content.

Use tabular numerals for comparable numeric values.

Use `CoreComponents.table/1` for staff listings. The `:numeric` column attribute aligns both the heading and values to the right. Give the table's scroll region a descriptive `label` so it can be reached by keyboard on narrow screens. Use the table's `reflow` option to retain explicit table roles when a responsive layout changes the display of native table elements.

### Row Actions

Use a single ellipsis button in the Actions column for contextual actions. Entity links and status controls belong in their corresponding data columns. The waiting list keeps the eligible Create reservation action directly available because staff use it while processing the queue. Entry removal and allocation deletion use contextual menus with their confirmation prompts.

Only display actions the current user is authorized to perform.

Use consistent action placement and styling across resource listings.

Use `CoreComponents.row_actions/1` for contextual actions. Give each menu a stable record-specific ID and a visible record label. The horizontal ellipsis opens a surface-colored popover with a subtle border and shadow. Align its right edge with the trigger and keep it within the viewport. The popover opens above the trigger when space below is limited and stays visible over scrollable tables.

Use 16 px icons and sentence-case labels for menu items. Place reservation cancellation after regular items, with a divider, danger-colored text, and its confirmation prompt. Use `CoreComponents.delete_section/1` for permanent deletion on resource edit pages. Allocations expose deletion in the event's allocation list, which is where staff manage saved allocations.

Opening the menu focuses an item. Use Up, Down, Home, and End to move between items. Escape returns focus to the trigger. Tab and Shift+Tab close the menu and continue through the page. Outside click and action selection also close the menu.

### Empty States

Display a concise and contextual message.

Examples:

- No productions available.
- No events available.
- No reservations found.
- No seating groups created.

Distinguish between an empty dataset and an empty filtered result.

Provide an appropriate next action where useful and authorized.

Use the table's `:empty` slot for controller-rendered listings. It uses the shared `empty_state/1` surface.

## 14. Production Listing

Display productions using the shared table styling and page layout.

### Page Header

- Page title: Productions
- Primary action: New production

### Resource Selector

The production listing has no parent resource selector.

### Listing Content

Display the production name using standard entity link styling.

Preserve all existing production information.

Where supported by existing functionality, provide:

- Number of associated events
- An Events link in the row menu
- Contextual edit actions

Recommended columns:

- Name
- Events, if available
- Actions

Do not introduce production attributes or states solely for presentation purposes.

Keep production-wide analytical summaries on the production detail page rather than in the listing.

### Actions

Put Events and Edit production in the contextual menu. Place deletion on the production edit page and explain its cascading consequences.

Preserve all existing production functionality, authorization rules, and deletion safeguards.

### Production Detail

Use the production name as the page title, an optional Production subtitle, and the existing authorized Edit production action. Do not repeat the name in a separate detail field.

Use the available content width, shared section headers, and subtle horizontal dividers. Use the compact page header followed by 16px top padding, and 16px margin plus 16px padding around section dividers, maintaining the standard 32px rhythm. Avoid decorative metric cards, shadows, and unnecessary icons. Overview metrics use four columns on desktop and two on mobile:

- Associated events, including inactive events.
- Total currently reserved seats.
- Overall occupancy: sum of reserved seats divided by sum of event capacities, never an average of event percentages. Show zero for zero capacity.
- Remaining physical capacity, distinct from public booking availability.

Place one shared occupancy bar below the metrics, with exact reserved seats and total capacity. Clamp only the visual fill to the available width. The Overview header links to the event listing filtered by this production. Do not duplicate its event rows or introduce a performance breakdown table.

Reservation activity offers Cumulative and Weekly presentations through ordinary GET links. Cumulative mode uses a vertical scale from zero to the production’s summed event capacity. Weekly mode scales from zero to the highest weekly seat count. Both include unlabeled gridlines at 25% and 75% of their respective vertical scales. Both use the same Monday-based UTC weeks from the first through the last dated active reservation, including weeks with no activity. Label the values as a retrospective analysis of **currently reserved seats grouped by reservation creation date**, not historical occupancy. Seat changes are attributed to the original creation date, cancellations contribute no seats, and deleted reservations are absent. Exclude undated seats from the chart and disclose their count if present. Show an empty state when no dated active reservations exist. Do not add historical tracking for this display.

Keep chart axes legible on mobile by placing text outside the scalable SVG. Label date ticks with the corresponding Monday date only. Show every weekly label on tablet and desktop (`sm` and above), and up to three labels on mobile. Omit the redundant chart caption and long inline explanations; retain the concise retrospective analysis description and document historical limitations here. Provide an accessible chart description and expandable exact weekly values using the shared table component, including its standard header styling, cell padding, numeric alignment, and row density.

Reservations shows active count (`seats > 0`), cancelled count (`seats = 0`), and Average group size using active reservations only. Empty productions display zero metrics.

Reports contains only All reservations, described as Reservation data across all events, with an Export action. Preserve the existing CSV format, authorization, behavior, and scope: the existing export includes **all productions**; its API scope will be revised separately. Do not add report types or export formats.

## 15. Event Listing

Display events using the shared table styling and page layout.

Keep this listing operational. Do not add optional aggregate summaries or production-wide analytics; those belong on the production detail page. Preserve each individual event's occupancy indicator and exact capacity values.

### Page Header

- Page title: Events
- Primary action: New event

### Resource Selector

Use production tabs as defined in the Parent Resource Selectors section.

### Listing Content

Recommended columns:

- Event
- Occupancy
- Remaining capacity
- Status
- Actions

Combine event code, date, time, and production where this improves readability.

Ensure that the production remains identifiable when All productions is selected.

Preserve access to all existing event information.

### Mobile Rows

Below the `sm` breakpoint, reflow the table into compact rows separated by subtle horizontal dividers. Put the linked event code, date, and time on the left, above the production name. Let the link and long production names wrap and rows grow with their content.

Align reserved and total seats, the occupancy bar, and the remaining physical capacity in a consistent right-hand column. Use right-aligned tabular numerals and place the shared contextual menu at the far right with a 44 × 44 px touch target. Show the event status, waiting-list signup configuration, and any Sold out label together on a compact secondary line that wraps as needed. Keep this information visible in every row.

Keep the production tabs horizontal and scrollable when they exceed the available width.

### Occupancy Indicator

Display:

- Reserved seats
- Total capacity
- A subtle horizontal occupancy bar

Example:

`192 / 202`

Use the primary or interactive color for the filled portion of the bar.

Display exact values alongside the indicator.

Occupancy is calculated as:

`reserved_seats / total_seats`

Handle zero capacity appropriately.

The visual bar should remain within its available width, even if exceptional data exceeds the expected range.

Do not treat occupancy as an indication of public booking availability.

### Remaining Capacity and Public Availability

Distinguish between:

- Remaining capacity: physically unreserved seats.
- Public availability: seats currently available for direct guest booking according to domain rules.

An active waiting-list entry reduces public availability to zero even when remaining capacity is positive.

Do not introduce independent availability calculations in web components. Use the existing business logic in the appropriate context.

Use unambiguous labels when displaying capacity or availability.

### Low Capacity

The event listing shows exact reserved and total seats with a visual occupancy bar, followed by remaining physical capacity. It uses a Sold out label when reservations fill a positive capacity. The waiting-list section also labels its seat count Remaining capacity because staff can book a party that fits even when the public form has zero availability. No low-capacity warning threshold is configured.

### Event Status

Clearly communicate:

- Active or inactive event
- Waiting list enabled or disabled
- Sold-out status where applicable

Do not confuse a waiting list being enabled with a waiting list containing active entries.

### Event Actions

Put Reservations, Waiting list, Seat allocations, and Edit event in the contextual menu. Use the event entity link for details and the event edit page for deletion.

## 16. Reservation Listing

Display reservations using expandable table rows on desktop.

### Page Header

- Page title: Reservations
- Primary action: New reservation
- Use the compact header to align the action with the title where space permits and shorten the gap above the event tabs.

### Resource Selector

Use event tabs as defined in the Parent Resource Selectors section.

### Listing Toolbar

At `sm` and above, keep the search field visible alongside the To do filter, Expand all, and Collapse all, with the result count aligned to the right. Use 16 px chevrons for the expand and collapse controls at all widths.

Below `sm`, start with the search disclosure button, To do filter, expand and collapse controls, and the result count. Let controls wrap on narrow screens. Opening the disclosure reveals the field below the toolbar and focuses it. The disclosure button or Escape closes the field, returning focus to the disclosure.

Filter reservations as staff type or clear the field. Show the active query and Clear control inside the search field. Clearing search removes only `q` from the URL. Search requires JavaScript. Event and To do navigation use the server and carry the active query. The To do filter displays its count and uses the outlined flag when inactive and the filled flag when selected.

### Listing Content

Recommended column order:

1. Expand/collapse control
2. Priority
3. Reservation code
4. Name
5. Seats
6. Status indicators
7. Actions

Include additional existing columns where operationally necessary.

Show the associated event in expanded reservation details for every event filter. Keep the Name column limited to the guest's name.

### Collapsed State

Display the primary reservation information in a compact row.

Do not repeat column headings for each reservation.

Use consistent column alignment across all reservations.

### Expanded State

- Display additional details immediately below the associated row.
- Use a muted surface background.
- Group related information logically.
- Avoid unnecessarily repeating information already visible in the main row.
- Preserve all existing reservation details and functionality.

### Expand/Collapse Controls

Use a consistent chevron icon:

- Right-facing: collapsed
- Down-facing: expanded

Expose accessible expanded states.

Provide global Expand all and Collapse all controls as tertiary utility actions.

### Reservation Status Indicators

Preserve existing flags and seating-related indicators.

Display To do first, the seating group link second, and the preferred row indicator third.

Use consistent icon sizes, semantic colors, and accessible descriptions.

The reservation attention flag uses the shared tertiary icon button in the desktop Flags column and mobile Flags section. Both resting states have a transparent background. Use a 20 px outlined flag in secondary text color for inactive and a 20 px filled flag in warning color for active. Keep the shared hover and press surfaces, visible keyboard focus, and 44 × 44 px target for coarse pointers. Keep the action tooltip and use `aria-pressed` to expose the state. Readers see the filled warning icon as a read-only indicator.

The preferred row indicator uses the same compact SVG on desktop and mobile. The balcony shows four equal vertical bars in row order above a straight platform outlined in secondary text color. Highlight selected rows with the interactive token and use the muted border token for the other rows. The accessible description identifies the preferred rows and specifies which are on the balcony.

Do not invent new reservation states solely for presentation purposes.

Do not treat attention flags as mutually exclusive reservation lifecycle states unless the existing domain model defines them that way.

### Reservation Actions

Reservation codes use standard entity link styling.

Put Edit reservation and eligible cancellation in the contextual menu. Put permanent deletion on the reservation edit page. Preserve authorization and confirmation safeguards for both operations.

### Implementation

Preserve existing:

- Priority ordering
- Search and filtering
- Event selection
- Reservation details
- Individual and global expand/collapse behavior
- Seating group membership
- Status flags
- LiveView update behavior

Pay particular attention to existing LiveView streams, DOM IDs, event handlers, and row updates.

Below the `sm` breakpoint, the summary places the disclosure on the left, the linked reservation code above the guest name, the right-aligned seat count, and the contextual menu at the far right. These five elements make up the mobile summary. Open summaries use the selected surface, and subtle horizontal dividers separate records.

Expanded mobile details use a muted surface and begin with a Flags section. It uses the same controls, indicators, and seating group link as the desktop Flags column, in the same order. The flags wrap as needed. A divider separates them from the metadata, where priority and creation date sit side by side and email, comments, and event information span the full width. Each disclosure controls the detail row immediately below its summary at every viewport size.

## 17. Seating Groups

Seating groups are subordinate to the reservation workflow.

Do not introduce a separate primary navigation item for seating groups.

### Section Header

- Section title: Seating groups
- Secondary action: Create seating group

Align the section title and action consistently with other section headers.

### Listing Content

Display seating groups using the shared table styling.

Recommended columns:

- Group
- Reservations
- Seats
- Priority

Group names use standard entity link styling.

Ensure the associated event remains identifiable if groups from multiple events are displayed.

Put Edit seating group in the contextual menu. Use the group editing page for deletion.

### Behavior

Place the shared search field in Available reservations on editable seating-group pages. Filter that table as staff type, matching reservation code, name, or guest comment. Preserve checked reservations even when the search hides them.

Preserve existing event scoping and group management behavior.

Preserve all existing:

- Group membership rules
- Shared priority rules
- Group creation and modification behavior
- Group dissolution rules
- Authorization requirements

Do not allow seating groups to combine reservations from different events.

Do not introduce new group states or attributes solely for presentation purposes.

## 18. Status Indicators

Use consistent semantic styling for existing application states.

| Meaning | Visual treatment |
|---|---|
| Active | Success icon or text |
| Inactive | Neutral icon or text |
| Requires attention | Warning icon |
| Low capacity | Warning text |
| Sold out | Explicit status label |
| Waiting list enabled | Neutral descriptive text |
| Waiting list disabled | Neutral secondary text |
| Error | Destructive icon or text |

### General Rules

- Use semantic colors only for meaningful states.
- Status indicators must not rely on color alone.
- Use text, recognizable icons, or accessible descriptions.
- Preserve existing domain-specific flag meanings.
- Distinguish between configuration, operational status, and attention indicators.
- Do not invent additional domain states.
- Avoid unnecessary status badges when plain text is sufficient.

Distinguish between a waiting list being enabled and a waiting list containing active entries.

## 19. Icons

Use the application's existing icon library.

- Standard inline icons: 16 px
- Standalone action icons: 18–20 px
- Consistent stroke weight
- Consistent alignment with adjacent text

Recommended icon semantics:

| Action or meaning | Icon |
|---|---|
| Create | Plus |
| Search | Magnifying glass |
| Edit | Pencil |
| Delete | Trash |
| Expand | Chevron right |
| Collapse | Chevron down |
| Expand all | Double chevron down |
| Collapse all | Double chevron up |
| More actions | Ellipsis |
| Requires attention | Flag |
| Time-related filter | Clock |
| Success | Check circle |

Preserve existing domain-specific icons where they communicate established meanings.

Provide accessible names for interactive icons.

Provide tooltips where an icon's meaning is not immediately obvious.

Avoid mixing multiple icon libraries.

Avoid decorative icons that do not improve comprehension or usability.

## 20. Forms

Use consistent styling for:

- Labels
- Text inputs
- Select controls
- Textareas
- Checkboxes
- Radio buttons
- Validation messages
- Help text
- Form actions

Place labels above their associated inputs unless a compact inline arrangement is more appropriate.

Use consistent control heights and border radii.

Display validation errors close to the associated input.

Do not communicate validation errors through border color alone.

Place primary and secondary form actions together in a consistent order.

Use descriptive action labels rather than ambiguous generic labels where appropriate.

Preserve existing validation, changeset, and submission behavior.

Do not modify domain validation rules solely for presentation purposes.

Shared inputs use a visible label, and inputs with validation errors use `aria-invalid` and reference the error text through `aria-describedby`. Keep authentication forms labeled and include appropriate password and email autocomplete hints. Guest reservation availability changes announce the relevant notice through a polite status region. Guest FAQs use native disclosures with keyboard-operable summaries.

## 21. Feedback and Interaction States

All interactive components should support appropriate:

- Default states
- Hover states
- Focus-visible states
- Selected or active states
- Disabled states
- Loading states

Use existing Phoenix flash messages for application feedback where appropriate. Shared flashes have unique IDs and a dedicated, labeled dismiss button. They fit inside the viewport on mobile.

Success, warning, and error messages should use semantic colors and descriptive text.

Prevent duplicate submissions where applicable.

Preserve confirmation dialogs for destructive operations.

Avoid unnecessary animations. Short transitions are acceptable when they improve interaction clarity.

Respect reduced-motion preferences.

The shared keyboard focus treatment is a 2 px interactive-colored outline with a 2 px offset. Use the surface-colored outline on the petrol header. Controls styled by the Tailwind forms plugin can use `focus-visible:outline-interactive` to replace its transparent focus outline.

Use the native Tailwind state variants with semantic colors. Use `hover:bg-surface-hover` for neutral hover surfaces and `aria-pressed:bg-selected` for toggle controls that expose their pressed state. Shared buttons use a muted surface and a disabled cursor when unavailable. The existing LiveView loading variants reduce opacity and show a wait cursor while Phoenix handles submission and any `phx-disable-with` labels. Use `motion-safe:` for optional transitions and animations.

## 22. Responsive Design

Support desktop, tablet, and mobile layouts.

Use existing Tailwind breakpoints.

### Desktop

- Horizontal resource tabs
- Horizontal toolbars
- Compact tables
- Direct access to frequent actions
- Efficient use of available width

### Tablet

- Horizontally scrollable resource tabs where necessary
- Allow toolbar controls to wrap
- Preserve important columns and actions
- Use horizontal table scrolling when appropriate

### Mobile

- Stack page headers and actions where necessary
- Use horizontally scrollable resource tabs
- Allow search and filter controls to wrap
- Reflow listings for events and reservations into compact rows and stack expanded reservation details
- Keep other wide tables within horizontal scroll regions
- Ensure important actions remain accessible
- Provide adequate touch targets

### General Rules

- Preserve consistent interaction patterns across resources.
- Do not maintain separate business logic for different viewport sizes.
- Avoid hiding essential information without an accessible alternative.
- Do not introduce alternative navigation structures solely for responsive styling.
- Ensure the existing global navigation remains usable on smaller screens.

## 23. Accessibility

Target WCAG AA.

- Use semantic HTML.
- Support keyboard navigation.
- Provide visible focus indicators.
- Ensure sufficient text and control contrast.
- Associate form labels with their inputs.
- Provide accessible names for icon-only controls.
- Communicate expanded, selected, current, and pressed states appropriately.
- Do not rely on color alone.
- Preserve logical focus order.
- Ensure contextual menus can be operated using the keyboard.
- Ensure dialogs provide appropriate focus management.
- Ensure scrollable resource selectors remain keyboard-accessible.
- Ensure responsive layouts preserve access to essential information and actions.

Prefer native HTML semantics over custom ARIA implementations.

## 24. Localization and Terminology

Follow the localization rules in `AGENTS.md`.

- Guest-facing text uses Gettext with German and English translations.
- Staff-facing admin text is written directly in English.
- Shared components use English on admin routes.
- Use sentence case consistently.

The document language follows the active Gettext locale. Authentication and account management use English. Shared guest feedback and reservation copy are available in German and English. Printable tickets and reservation cards retain their German labels and declare German on the card.

### Preferred Administrative Terminology

| Preferred | Avoid |
|---|---|
| Productions | Listing Productions |
| Events | Listing Events |
| Reservations | Listing Reservations |
| Seating groups | Groups, where ambiguous |
| Reservation code | Inconsistent reservation identifiers |
| New production | New Production |
| New event | New Event |
| New reservation | New Reservation |
| Create seating group | Create Seating Group |
| Waiting list | Inconsistent terminology |
| Remaining capacity | Ambiguous seat availability labels |
| Public availability | Ambiguous booking availability labels |

### Resource Terminology

- Production refers to the theatre play.
- Event refers to an individual performance of a production.
- Reservation refers to a seat reservation for an event.
- Seating group refers to a group of reservations belonging to the same event.

Preserve established domain terminology when it carries specific business meaning.

Do not rename internal modules, schemas, fields, or identifiers solely to harmonize user-facing terminology.

## 25. Shared Components

Implement reusable presentation components in the web layer.

The principal shared components live in `CoreComponents`. Extend existing components and use local markup for one-off displays.

| Component | Responsibility |
|---|---|
| `button`, `button_classes`, `link_classes` | Action hierarchy and link treatments |
| `page_header` | Page title and primary action |
| `section_header` | Section title and secondary actions |
| `resource_tabs` | Parent resource selection |
| `button` with `:filter` | Selectable filters |
| `search_input` | Search and clear controls |
| `listing_toolbar` | Search, filters, utility controls, result count |
| `table` and its `:details` slot | Shared tables and expandable reservation details |
| `table_details_controls` | Expand all and Collapse all controls for a listing |
| `row_actions` | Contextual record actions |
| `empty_state` | Empty listings and filtered results |
| `simple_form`, `input`, `error` | Form layout, controls, and validation |
| `list`, `flash_group`, `faq` | Detail lists, feedback, and guest disclosures |

Seat allocations use an in-page tablist with arrow, Home, and End key navigation. The same allocated reservations table serves screen and print, with compact cell spacing in print. The existing seat-map palette identifies reservations and seating groups. Visible reservation codes and group numbers communicate the same identities in text. Ticket and reservation card layouts retain their print-specific grid and typography.

### Implementation Rules

- Prefer extending existing Phoenix CoreComponents.
- Use a single shared resource tab component for production and event selection.
- Use the same table conventions across all administrative resources.
- Keep components focused on presentation and interaction.
- Pass domain values and authorization information into components where appropriate.
- Do not move queries, persistence, authorization decisions, or domain calculations into presentation components.
- Avoid unnecessary component abstractions for one-off layouts.
- Avoid duplicating shared component styling in individual templates.

Use the project's existing CSS and Tailwind conventions.

Do not introduce additional UI frameworks or component libraries.

## 26. Visual References

Visual references are stored in `docs/mockups/`.

Mockups communicate:

- Layout
- Information density
- Visual hierarchy
- Spacing
- Alignment
- Component relationships

Mockups are not pixel-perfect specifications.

They may contain synthetic data, illustrative controls, or simplified information.

### Rules

- Do not introduce features, navigation items, domain states, or business rules solely because they appear in a mockup.
- Preserve existing functionality even when information or controls are omitted from a mockup.
- Use actual application data and existing domain logic.
- Preserve the existing logo, global navigation, and branded header, regardless of their representation in mockups.
- Use horizontal resource tabs for both production and event selection, regardless of alternative selectors shown in older mockups.
- Follow the design system when a mockup depicts inconsistent colors, dimensions, or component styling.
- Do not include real guest names, contact information, reservation tokens, or other personal information in committed mockups.

## 27. Implementation and Maintenance

When introducing or changing UI components:

1. Review existing implementations.
2. Follow the design tokens and component conventions in this document.
3. Extend existing shared components before introducing new ones.
4. Preserve existing functionality and domain rules.
5. Review responsive behavior and accessibility.
6. Add or update relevant tests.
7. Update this document when shared design conventions change.

### Avoid

- Hardcoded colors in individual templates
- Duplicated component styling
- Unnecessary local CSS overrides
- Additional UI frameworks
- Decorative elements without functional purpose
- Unnecessary architectural abstractions
- Changes to generated assets
- Changes to business logic solely for presentation purposes

### Verification

Follow all development and testing instructions in `AGENTS.md`.

Before considering implementation work complete:

- Run `mix test`.
- Run relevant frontend build checks.
- Review affected pages at representative desktop, tablet, and mobile viewport sizes.
- Verify that existing functionality remains intact.
- Document justified deviations from this design system.

Do not execute `mix format`.

If browser automation or screenshot tooling is already available, use it to inspect representative pages.

## 28. Source of Truth

In case of conflicting requirements, use the following precedence:

1. Domain rules, security requirements, and constraints in `AGENTS.md`
2. Explicit implementation requirements
3. This design system
4. Visual mockups

A visual redesign must never override application correctness, authorization, reservation capacity constraints, guest access rules, seating group rules, or waiting-list behavior.

The design system defines the intended presentation and interaction patterns. Existing contexts remain responsible for business rules.

Where the design system requires functionality that does not currently exist, implement only the explicitly required scope using conventional Phoenix patterns.
