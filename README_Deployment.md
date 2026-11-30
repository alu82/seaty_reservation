# Deploy a standalone release to a VPS

Use `build-deploy.sh` after the one-time setup below. The script builds the release with Podman, transfers it to the selected host, runs migrations, and restarts the service. The manual release steps below cover the same workflow.

---

## 0. Prerequisites (once)

The build machine needs Podman, SSH, and rsync. The VPS needs rsync, a `seaty` service account, a systemd service named `seaty` that runs the release from `/opt/seaty`, and a writable directory for the SQLite database. This setup uses Caddy to proxy HTTPS to the application port.

Configure the SSH alias for the target environment in `~/.ssh/config`. The script uses `seaty-test`, `seaty-int`, or `seaty-prod`.

```sh
Host seaty-prod
    HostName <host-ip>
    User root
    IdentityFile <path-to-ssh>
```

## 1. Configure DNS (once)

Create an **AAAA** record in Cloudflare.

Example:

| Type | Name | Content                 |
| ---- | ---- | ----------------------- |
| AAAA | @    | `<server IPv6 address>` |

Enable the Cloudflare proxy (orange cloud).

Restart Caddy.

---

## 2. Configure environment variables (once)

Set the deployment environment in `/etc/seaty/seaty.env`:

```sh
PHX_SERVER=true
PORT=4000
PHX_HOST=example.com
DATABASE_PATH=/var/lib/seaty/seaty_reservation.db
TZ=Europe/Berlin
SECRET_KEY_BASE=xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx

SY_API_URL=https://example.com

SY_SMTP_USER=mail@example.com
SY_SMTP_PASSWORD='xxxxxxxxxxxxxxxxxxxxxxxxx'
```

For an existing deployment, keep `DATABASE_PATH` pointed at its SQLite database. Set `TZ` or the host time zone to the local time used when entering performances. Waiting-list cutoffs use the application's local clock.

Set the optional `SY_MAIL_SUBJECT` to customize the subject prefix for reservation confirmations.

Restrict access to the environment file:

```sh
chown root:seaty /etc/seaty/seaty.env
chmod 640 /etc/seaty/seaty.env
```

---

## 3. Build the release

### With the container build file

```bash
rm -rf _build/prod/rel/seaty_reservation 

# Build image
podman build -t seaty-builder -f Containerfile .

# Create temporary container
podman create --name seaty-build seaty-builder

# Extract release
podman cp seaty-build:/app/_build/prod/rel/seaty_reservation _build/prod/rel/

# Remove temporary container
podman rm seaty-build
```

## 4. Upload the release

Copy the release to the server:

```bash
ssh seaty-prod 'systemctl stop seaty'
```

```bash
rsync --delete -avz \
  _build/prod/rel/seaty_reservation/ \
  seaty-prod:/opt/seaty/
```

The release should be owned by the application user:

```bash
ssh seaty-prod 'chown -R seaty:seaty /opt/seaty'
```

---

## 5. Run database migrations

Execute the release migration command:

```bash
ssh seaty-prod \
  'sudo systemd-run --wait --collect --pipe \
    --property=User=seaty \
    --property=WorkingDirectory=/opt/seaty \
    --property=EnvironmentFile=/etc/seaty/seaty.env \
    env -u PHX_SERVER \
    /opt/seaty/bin/seaty_reservation eval "SeatyReservation.Release.migrate()"'
```

---

## 6. Start the application

```bash
ssh seaty-prod 'systemctl start seaty'
```

Enable automatic startup:

```bash
ssh seaty-prod 'systemctl enable seaty'
```

---

## 7. Useful commands

Check the application status:

```bash
systemctl status seaty
```

View application logs:

```bash
journalctl -u seaty -f
```

Verify that Phoenix is listening:

```bash
ss -ltnp
```

Expected:

```sh
0.0.0.0:4000
```

or

```sh
[::]:4000
```

Caddy status:

```bash
systemctl status caddy
```

Caddy logs:

```bash
journalctl -u caddy -f
```

Memory usage:

```bash
free -h
```

Disk usage:

```bash
df -h
```
