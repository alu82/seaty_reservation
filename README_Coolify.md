# Deploy with Coolify

Create a Git-based application in Coolify and select **Dockerfile** as its build method. Use the repository root as the base directory and `Dockerfile` as the Dockerfile location. Set **Ports Exposes** to `4000` and add the public domain.

Add a persistent volume in **Configuration → Persistent Storage** with destination path `/data`. The container runs as UID/GID `10001`, so a directory bind mount must be writable by that user. The SQLite database is stored at `/data/seaty_reservation.db` by default. Back up this volume; replacing the container without it loses reservations.

Set these runtime environment variables in Coolify:

| Variable | Value |
| --- | --- |
| `PHX_HOST` | Public hostname without `https://` |
| `SECRET_KEY_BASE` | A secret generated with `mix phx.gen.secret` |
| `SY_API_URL` | Public URL with `https://`, used in reservation emails |
| `SY_SMTP_USER` | SMTP account and sender address |
| `SY_SMTP_PASSWORD` | SMTP password |

The image sets `PORT=4000`, `PHX_SERVER=true`, `DATABASE_PATH=/data/seaty_reservation.db`, and `TZ=Europe/Berlin`. Waiting-list cutoffs use that local time. Set the optional `SY_MAIL_SUBJECT` to customize the subject prefix for reservation confirmations. Keep the existing `SECRET_KEY_BASE` when moving an existing installation.

The container runs Ecto migrations before starting the web server. To move the current SQLite database, stop the old application first, copy its database into the Coolify volume as `/data/seaty_reservation.db`, and ensure UID/GID `10001` can write it. Then deploy the new application. Do not run both installations against the same SQLite file.

### Create the first admin on a fresh installation

In the application terminal, set `SY_ADMIN_EMAIL` for the one-time release command. The operator chooses the email address. The command skips creation if an admin already exists.

```sh
env -u PHX_SERVER SY_ADMIN_EMAIL=admin@example.com bin/seaty_reservation eval 'SeatyReservation.Release.create_first_admin()'
```

The admin opens `/users/log_in`, requests a code, and enters it in the same browser. Admins can then invite other staff from **Users**.

### Upgrade an existing installation to email-code sign-in

The cutover drops password hashes and invalidates staff sessions, remembered sign-ins, and old staff account links. Existing staff keep their roles and sign in again using their current email addresses. Guest reservation links stay valid.

1. Rehearse on an isolated copy of the production database. Review staff email addresses, verify code delivery to an existing admin via production SMTP, and verify that the previous release starts from the pre-cutover backup.
2. Pause public traffic and stop the old application. Take and verify a SQLite backup using SQLite's backup operation or a consistent offline snapshot that includes committed WAL data. Keep the backup and previous release available.
3. Deploy the new release. The container runs migrations before starting the server. With public traffic still paused, verify that an existing admin can sign in with a code, a previously authenticated browser must sign in again, and an existing guest reservation link works.
4. Reopen traffic after those checks pass. If a check fails, stop the new release, restore the verified SQLite backup, and restart the previous release before reopening traffic. Restoring that backup after reopening would discard subsequent bookings and other changes.
