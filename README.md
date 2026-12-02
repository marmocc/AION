# First Boot Setup

## 1. SSH into the server as `core`

SSH is bound to the two private interfaces only, and SFTP is disabled:

```bash
ssh core@192.168.1.100   # LAN
ssh core@10.0.0.1        # direct link
```

The private interface addresses are configured outside Butane, by the
NetworkManager keyfiles embedded in the ISO. SSH will not start if they are
missing.

SFTP is disabled, so plain `scp` will not work. Use `rsync` over SSH, or
force the legacy protocol with `scp -O`.

## 2. Inject secrets into Podman

Run these as `core` (rootless Podman), without `sudo`:

```bash
printf '%s' 'CLOUDFLARE_TOKEN' | podman secret create cloudflare_token -
printf '%s' 'kopia:WEBDAV_PASSWORD@/:rw' | podman secret create webdav_auth -
```

`webdav_auth` is a dufs auth rule: username `kopia`, the password, and
read-write access to the whole served repository directory. Use a password
that contains none of `:`, `@`, `,` or `|` (for example,
`openssl rand -base64 24`).

## 3. Restart containers

```bash
systemctl --user daemon-reload
systemctl --user restart cloudflared kopia-webdav
```

## 4. Cloudflare Tunnel

In the Cloudflare dashboard, add a public hostname:

- **Hostname:** `dav.marmo.cc`
- **Service:** `http://kopia-webdav:5000`
- **Cache rule:** bypass cache for `dav.marmo.cc/*`
- **Bots/WAF:** if Kopia requests are challenged, add a skip rule for this
  hostname or disable Bot Fight Mode for the zone

Keep Kopia's default pack size (20 MB, well under Cloudflare's 100 MB
request limit). On a very slow uplink, lower `--max-pack-size-mb` if
Cloudflare returns 524 timeouts.

The same endpoint is also published on the LAN at
`http://192.168.1.100:8080` and `http://10.0.0.1:8080`. Those are plain HTTP;
use the public HTTPS endpoint from untrusted networks.

The dufs web UI is enabled and shows the encrypted repository blobs. It is
not useful for browsing backups; Kopia clients do that.

## 5. Create the Kopia repository

Run this once from the first client:

```bash
export KOPIA_PASSWORD='<repository password>'

kopia repository create webdav \
  --url=https://dav.marmo.cc/ \
  --webdav-username=kopia \
  --webdav-password='<WEBDAV_PASSWORD>'
```

From every other client:

```bash
export KOPIA_PASSWORD='<repository password>'

kopia repository connect webdav \
  --url=https://dav.marmo.cc/ \
  --webdav-username=kopia \
  --webdav-password='<WEBDAV_PASSWORD>'
```

There are two different passwords:

- `WEBDAV_PASSWORD` authenticates to dufs (the `webdav_auth` secret).
- `KOPIA_PASSWORD` encrypts the repository. It never leaves the clients and
  is **not** stored on AION. Losing it means losing the backups.

## 6. Verify

Check the backend directly on the LAN:

```bash
curl -u 'kopia:WEBDAV_PASSWORD' \
  http://192.168.1.100:8080/__dufs__/health
```

Then exercise the repository from a client:

```bash
kopia repository status
kopia snapshot create /path/to/data
kopia snapshot list
kopia restore <snapshot-id> /tmp/restore-test
```

If the public hostname fails but the LAN endpoint works, the problem is in
the Cloudflare Tunnel ingress or WAF rules, not in dufs.

Logs:

```bash
journalctl --user -u kopia-webdav -u cloudflared
podman logs kopia-webdav
```

## Reprovisioning

Butane only runs at first boot, so removing users or units requires
reinstalling Fedora CoreOS with a freshly built Ignition config.

Validate locally from the repository root (the `-d .` is required because
the config references `assets/`):

```bash
butane -d . --strict --pretty config.bu > config.ign
```

To build the install ISO, push to `master` and then manually run the
**Compile Ignition and Generate ISO** workflow. The workflow:

1. Transpiles `config.bu` into `config.ign`.
2. Fetches the latest Fedora CoreOS live ISO.
3. Embeds `config.ign`, the target disk, and `assets/*.nmconnection`
   (for both the live environment and the installed system).
4. Uploads `image.iso`.

Write `image.iso` to a USB drive and boot it. It installs automatically
to `TARGET_DISK` from `.github/workflows/build.yml`.

- The external disk is not wiped and must keep the BTRFS label `DISK1`
  (mounted at `/var/mnt/data`).
- `/var/mnt/data/kopia` is created at boot by `systemd-tmpfiles` from
  `/etc/tmpfiles.d/kopia.conf`.
- Any old `/var/mnt/data/marmocc` data is left in place; remove it
  separately.
- The `10.0.0.1`/`192.168.1.100` addresses come from
  `assets/*.nmconnection`; if you install manually instead of using the
  workflow, pass them with `--network-keyfile` or `--copy-network`, or
  sshd will not be able to bind.
