# SeatyReservation

Phoenix application for theatre seat reservations, using SQLite, LiveView and local email previews.

## Waiting lists

Guests join through the reservation form when their full party cannot book directly. The confirmation email acknowledges the entry and gives the box-office address for withdrawal requests. Each guest chooses a cutoff of 30 minutes, 1 day, 2 days, 3 days, or 1 week before the performance.

On the event detail page, **Waiting list** shows entries in arrival order with the guest's comments, cutoff, and balcony preference. Editors and admins can choose **Create reservation** for any party that fits the seats currently available. This sends the reservation confirmation and saves any balcony consent as an internal note for staff when assigning seats. Use **Remove** when a guest asks to withdraw.

The event overview shows **Waiting list** as **Yes** or **No**. It defaults to **Yes**. Set it to **No** in event settings to close new signups for that performance.

Existing entries keep their priority even when signup is closed. While the list has an active entry, available seats go through staff booking. Once all entries have been booked, removed, or expired, guests can book any remaining seats directly while online reservations are open.

## Reservation follow-ups

Use **To do** in **Reservations** to see active bookings with an open follow-up. Staff can flag a booking, mark the follow-up done, or reopen it.

## Seating groups and allocations

1. In **Reservations**, select the performance and scroll to **Groups**. Editors and admins can choose **Create seating group**, select at least two active reservations, then choose **Review group** and **Save group**.
2. Open a group by its number to view its members. To change membership, update the selection and review it before saving. To set the same priority for every member, use **Set priority** under **Group settings**. Deleting a group keeps its reservations and their current priorities.
3. Open the performance’s event detail page. Under **Allocations**, editors and admins can choose the settings and select **Create Allocation**. Open the saved allocation to see the seat plan and any unseated reservations under **Not Allocated**. New allocations show the settings and number of states visited under **Search details**.

**Distance range** controls how far the allocator can go beyond the best available distance score when a group or individual reservation has no preferred rows. The default is 8. **Search budget** caps how many states the allocator can explore when the first pass leaves groups unseated. The default is 10,000, with options for 25,000 and 50,000.

A partial result is saved with the best plan found. If the search reached its budget, a complete plan may still exist, so try a larger budget if available. If the search finished with groups still unseated, try a different distance range.

For printable materials, open a saved allocation and use the **Tickets** or **Reservation Cards** tab.

## Local development on Ubuntu Server 26.04 ARM64

Runtime versions are pinned in [mise.toml](mise.toml):

| Runtime | Version | Reason |
| --- | --- | --- |
| Erlang/OTP | 28.5.0.9 | Matches the container builders and fixes CVE-2026-124286 |
| Elixir | 1.20.5-otp-28 | Matches `Dockerfile` and `Containerfile`; satisfies `mix.exs` and the locked dependencies |
| Node.js | 24.21.0 | Node 24 LTS; the project has no existing Node version requirement |

Assets use the standalone binaries managed by Mix: esbuild **0.17.11** and Tailwind **3.3.2**, as configured in `config/config.exs`. There is no `package.json` or npm install step. Hex packages remain pinned by `mix.lock`.

### Prerequisites

For a conventional setup, ask an administrator to install these Ubuntu packages. The commands below do not install them or change system configuration.

| Package | Purpose |
| --- | --- |
| `build-essential` | C compiler, make and libc headers for bcrypt's native extension and SQLite's source-build fallback |
| `binutils` | Assembler and linker (also required by the rootless helper; already present on the setup host) |
| `inotify-tools` | `inotifywait`, used by Phoenix live reload on Linux |
| `curl`, `ca-certificates` | Download mise, runtimes and dependencies over HTTPS |
| `git` | Clone the repository |
| `libssl3t64`, `libncurses6`, `libtinfo6`, `libstdc++6`, `zlib1g` | Runtime libraries for the precompiled Erlang and asset tools |

No system Erlang, Elixir, Node.js, SQLite server or `erlang-dev` package is needed: mise's Erlang distribution includes the NIF headers, and Exqlite bundles SQLite.

If `build-essential` and `inotify-tools` are missing and administrator installation is unavailable, use the repository's rootless alternative:

```sh
bash scripts/install-local-build-tools.sh
export PATH="${XDG_DATA_HOME:-$HOME/.local/share}/seaty-dev/bin:$PATH"
```

This Ubuntu 26.04 ARM64 helper uses `apt-get download` and `dpkg-deb -x` to extract packages under your user data directory. It installs no packages into the system and does not run maintainer scripts. It downloads `gcc-15-aarch64-linux-gnu`, `cpp-15-aarch64-linux-gnu`, `gcc-15-base`, `libgcc-15-dev`, `libc6-dev`, `linux-libc-dev`, `libisl23`, `libmpc3`, `libmpfr6`, `libgmp10`, `libzstd1`, `zlib1g`, `make`, `libinotifytools0`, and `inotify-tools`. These provide the compiler, headers, compiler libraries and file watcher. Existing Ubuntu package indexes and the runtime libraries listed above are required; ask an administrator to refresh stale indexes if downloads fail.

### Install runtimes and dependencies

Install mise into your home directory if it is not already available (see the [official installation instructions](https://mise.jdx.dev/getting-started.html)):

```sh
curl -fsSL https://mise.run -o /tmp/seaty-install-mise.sh
sh /tmp/seaty-install-mise.sh
export PATH="$HOME/.local/bin:$PATH"
```

From the repository root:

```sh
mise trust
mise install
mise exec -- elixir --version
mise exec -- node --version
mise exec -- mix local.hex --force
mise exec -- mix local.rebar --force
mise exec -- mix setup
mise exec -- mix test
```

The repository explicitly selects Ubuntu 26.04 precompiled Erlang builds because [mise does not detect that target automatically](https://mise.jdx.dev/lang/erlang.html). Use a current mise version that supports `erlang.precompiled_os = "ubuntu-26.04"` (this setup was verified with mise 2026.10.6). Installation stays in your home directory.

`mix setup` fetches Hex dependencies, compiles native extensions, creates and migrates `seaty_reservation_dev.db`, seeds a Development production with six future events (`DEV1`–`DEV6`), and downloads/builds the ARM64 asset tools. Re-running setup preserves the sample events. After those dates pass, create new events through the admin UI. Tests create/migrate a separate `seaty_reservation_test.db`; neither database is committed.

Set `SY_DATABASE_PATH` to override the development database location. Relative paths resolve from `config/`; the default is in the repository root. Use a writable path and never point development at a production database.

### Start development

```sh
mise exec -- mix phx.server
# Or, for an interactive shell:
mise exec -- iex -S mix phx.server
```

Visit [localhost:4000](http://localhost:4000) and view captured emails in the [local mailbox](http://localhost:4000/dev/mailbox/). SMTP credentials are unnecessary for development and tests. The development server listens on all interfaces on port 4000. For a remote server, an SSH tunnel (`ssh -L 4000:localhost:4000 your-server`) makes the application available in your local browser.

All commands use `mise exec`, so shell configuration changes are unnecessary. To use `mix`, `elixir` and `node` directly in the current Bash session, run `eval "$(mise activate bash)"`. For a persistent user-local tool path, add it to an ignored `mise.local.toml`:

```toml
[env]
_.path = ["/absolute/path/to/your/.local/share/seaty-dev/bin"]
```

Run `mise trust mise.local.toml` after creating that file. Keep personal paths and secrets out of the committed `mise.toml`.

### Create the first admin user

Setup creates sample events. A server operator can create the first staff admin by supplying their email address.

```sh
read -r -p "Admin email: " SY_ADMIN_EMAIL
export SY_ADMIN_EMAIL
mise exec -- mix run -e 'SeatyReservation.Release.create_first_admin()'
unset SY_ADMIN_EMAIL
```

Open [the sign-in page](http://localhost:4000/users/log_in), request a code, and enter it in the same browser. In development the code appears in the [local mailbox](http://localhost:4000/dev/mailbox/). The command skips creation if an admin already exists. Admins can invite staff from **Users**.

For an existing deployment, follow the [email-code cutover instructions](README_Coolify.md#upgrade-an-existing-installation-to-email-code-sign-in).

## DB Migration

```sh
mise exec -- mix ecto.gen.migration <name>

mise exec -- mix ecto.migrate
```

The seating group migration carries forward legacy group numbers that have at least two active reservations on the same event. Cancelled reservations and active reservations from groups with fewer than two active members are left ungrouped. If migrated members had different priorities, they receive the same rounded, seat-weighted average priority.

## Deployment

- [Standalone VPS deployment](README_Deployment.md) uses `build-deploy.sh` to build and upload the release, migrate the database, and restart the systemd service.
- [Coolify deployment](README_Coolify.md) uses `Dockerfile` and a persistent SQLite volume. The container runs migrations on startup.

## Learn more

* Official website: <https://www.phoenixframework.org/>
* Guides: <https://hexdocs.pm/phoenix/overview.html>
* Docs: <https://hexdocs.pm/phoenix>
* Forum: <https://elixirforum.com/c/phoenix-forum>
* Source: <https://github.com/phoenixframework/phoenix>

## Backlog

- [ ] Let guests cancel their own reservations before the performance starts.
- [ ] Consider a simple CAPTCHA.
- [ ] Attach an ICS file to reservation confirmations.

## Interface language

The staff interface uses English. Guest-facing text uses Gettext for German and English.
