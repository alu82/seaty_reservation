
# SeatyReservation

Phoenix application for theatre seat reservations (Südtiroler Volksbühne). Guests reserve seats and receive private reservation links by email. Staff manage reservations through an authenticated admin interface.

## Stack

Elixir, Phoenix 1.7, Ecto, SQLite, LiveView, Swoosh, Tailwind, esbuild, Gettext (`de`, `en`).

## Architecture

Follow standard Phoenix and Ecto conventions.

- `lib/seaty_reservation/`: business logic, persistence, queries, changesets, and email orchestration.
- `lib/seaty_reservation_web/`: controllers, LiveViews, components, and routing.
- Primary contexts: `Events`, `Reservations`, `Allocations`, `Productions`.
- Keep controllers thin and business logic in contexts.
- Schemas define fields, associations, and changesets only.
- Extend existing contexts and components before introducing new ones.
- Prefer simple, idiomatic solutions over custom abstractions.

## UI/UX

Prioritize clarity, information density, consistency, accessibility, and efficient workflows.

### Design System

- Follow `docs/design-system.md` and preserve the petrol-colored branding.
- Use semantic design tokens instead of hardcoded colors.
- Reuse shared components in `lib/seaty_reservation_web/components/`.
- Use Tailwind and existing frontend dependencies; no additional UI frameworks.
- Treat `docs/mockups/` as visual references, not pixel-perfect specifications.
- Update the design system when shared conventions change.

### Interactive Elements

- Maintain a clear hierarchy of primary, secondary, tertiary, and destructive actions.
- Generally use one visually dominant primary action per page.
- Distinguish navigation, filters, statuses, and actions.
- Keep frequent actions directly accessible; use contextual menus for secondary actions.
- Preserve authorization checks and destructive action safeguards.

### Layout and Typography

- Use consistent headers, spacing, typography, border radii, links, icons, and interaction states.
- Prefer compact layouts; avoid excessive whitespace, decorative cards, shadows, and unnecessary animations.
- Use sentence case for headings, labels, and buttons.
- Use consistent table styling and numeric column alignment.
- Prefer expandable rows for additional record details.
- Highlight rows only when communicating meaningful states.
- Keep relevant operational information visible.
- Adapt listings and toolbars to smaller screens.

### Accessibility

- Ensure keyboard navigation, visible focus states, semantic HTML, and accessible names.
- Provide tooltips for ambiguous icon-only controls.
- Ensure sufficient contrast; never rely on color alone.

### Browser Validation

For changes affecting UI layout or interactions:

- Use headless Playwright with the existing Chromium installation.
- Check relevant desktop, tablet portrait, tablet landscape, and mobile viewports.
- Capture and visually inspect screenshots for layout changes.
- Verify affected interactions, accessibility, overflow, clipping, and console errors.
- Fix issues introduced by the change and repeat validation.
- Add browser regression tests for critical flows where Phoenix tests are insufficient.
- Report any checks that could not be performed.

Use isolated test data, store temporary artifacts in `/tmp`, and stop temporary processes after testing.

## Domain Rules

### Events and Productions

- An event represents a performance with a date, `total_seats`, `active`, and `waitlist_enabled` (default: true).
- Every event belongs to a production and has many reservations.
- A production groups events and has a name.
- Deleting a production cascades to its events and related reservations.

### Reservation Codes

`Reservations.get_next_code/1` generates `event.code <> zero-padded counter` (e.g. `ABC001`), widening to four digits on collision. Codes are unique within an event.

### Priority

- Higher `prio` values take precedence; ties are broken by reservation code.
- New reservations receive the event's lowest nonzero priority minus 5, or 995 if none exists.
- Cancelled reservations always have `prio = 0`.

### Seating Groups

- A group belongs to one event and contains at least two active reservations. Each reservation belongs to at most one group.
- Creating a group or adding members assigns the rounded, seat-weighted average priority to all selected members.
- Staff can set a shared priority on the group page.
- Removing a member preserves its priority; cancellation clears membership and resets priority to zero.
- Groups dissolve below two members. Deletion or dissolution preserves remaining reservations and priorities.

### Guest Access

- Guests access reservations through `/reservations/:id?token=...` without logging in.
- Tokens are generated from 32 random bytes (`:crypto.strong_rand_bytes`), base64-encoded and truncated to 32 characters.
- Preserve existing reservation links and token-based access.

### Cancellation

Soft cancellation sets:

- `seats = 0`
- `prio = 0`
- `internal_comment = "storniert"`

Send a cancellation email. Permanent deletion requires reservation delete permission and uses a separate action.

### Capacity

Creation and updates must enforce:
test
`reserved + requested <= total_seats`

Never remove or bypass capacity guards.

### Waiting Lists

- Each entry covers the guest's full party for one performance. Multiple entries may share an email address.
- Guests can join an active performance's waiting list when enabled and their request exceeds public availability.
- Active waiting-list entries reduce public availability to zero until the list clears.
- Signup and direct booking recheck availability in the `Reservations` context.
- Guests select a cutoff relative to the performance's local start time.
- Expired entries are excluded immediately and cleaned up on successful signup for the same performance.
- Staff see entries in arrival order and may book any active entry that fits.
- Reservation creation and entry consumption must be atomic; send confirmation after commit.
- Guests withdraw by emailing the box office.
- Booking requires reservation update permission; removing entries requires reservation delete permission.
- Balcony consent defaults to false. Positive consent is copied into the reservation's internal comment.

### Allocation

`Allocations` assigns each reservation or seating group one contiguous block within a row. A greedy priority-based pass is followed by bounded backtracking for unseated groups, retaining the best result and favoring higher-priority groups.

Allocations are persisted and managed through the event detail page.

### Authorization

Role-based access is enforced by `Authorization` and router pipelines:

- `:authenticated`: requires login (`UserAuth.require_authenticated_user/2`).
- `:authorized`: checks route permissions declared via `private: %{authorization: {:action, Schema}}` (`UserAuth.check_authorization/2`).

Guest routes (`/`, `/reservations/new`, `/reservations/:id`, `POST /reservations`) use `:authorized` only. All admin routes require both pipelines.

Roles defined in `Authorization.can/1` (`User.role`, `Ecto.Enum`):

- `anonymous`: create/show reservations.
- `user`: same as anonymous; default for new accounts.
- `reader`: read events, productions, reservations, seating groups, and allocations.
- `editor`: full CRUD on reader resources.
- `admin`: full CRUD including users.

Never expose admin functionality outside both pipelines.

## Development

### Environment

- Use project-defined runtime versions through mise.
- Prefer installed tools and dependencies.
- Reuse the existing Playwright and Chromium installation.
- Do not use sudo or bypass privilege restrictions.
- Report missing system dependencies instead of manually extracting OS packages.

### Setup

```sh
mix setup
mix phx.server
```

### Implementation

- Follow existing patterns and keep changes minimal and localized.
- Preserve existing functionality, domain rules, and public APIs unless explicitly changing them.
- Derive relevant tests independently.
- Add or update tests for behavioral changes and regression tests for bug fixes.
- Cover relevant edge cases and failure paths.
- Never weaken tests to make them pass.
- Create Ecto migrations for schema changes in `priv/repo/migrations/`.
- Use `SY_` environment variables for runtime configuration.
- Never commit secrets or edit generated assets under `priv/static/assets/`.

### Localization

- Customer-facing text: Gettext with German and English translations.
- Staff-facing admin text: English, including shared components on admin routes.

### Verification

Before completing implementation:

- Run `mix test`.
- Review the diff for correctness, security, and unnecessary complexity.
- Perform browser validation when applicable.
- Report failed or unavailable checks.

Do not execute `mix format`.

## Important Files

- `README.md`: setup and deployment
- `mix.exs`: dependencies
- `config/runtime.exs`: runtime configuration
- `build-deploy.sh`: production build
- `docs/design-system.md`: UI/UX conventions
- `docs/mockups/`: visual references
