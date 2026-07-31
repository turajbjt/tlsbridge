# TLS Bridge for Unraid

**Version:** [0.1.0](./VERSION) — see [CHANGELOG.md](./CHANGELOG.md)

Forward HTTPS proxy (Squid **ssl_bump** / TLS MITM) so **legacy clients** that only speak **TLS 1.0** can reach modern HTTPS sites that require **TLS 1.2+**.

Designed for **Unraid 7.3.2** via Docker / Community Apps, and publishable from **GitHub**.

> **Status:** v0.1.0 MVP — validated on Fedora 44 (host) and **Fedora 14 VM** through the bridge.

## What problem this solves

Archive mirrors and most of the web now require TLS 1.2+. Older systems cannot complete those handshakes. TLS Bridge runs on Unraid (or any Docker host), accepts weak TLS from those clients (via SSL bumping), and re-encrypts outbound with modern TLS.

```text
Legacy client  --TLS 1.0-->  TLS Bridge  --TLS 1.2+-->  Internet
```

## Security (read this)

- This **decrypts HTTPS** for traffic that uses the proxy. Only use it for systems you control.
- Default allowlist is **RFC1918** private ranges. Do **not** expose port `3128` (or `8089`) to the public internet.
- **Normal devices are unaffected** unless they set this proxy **or** install the Bridge CA. Serving `ca.pem` on port `8089` does not redirect anyone else’s traffic.
- Stop/disable the container when you do not need it.
- Installing the Bridge CA on a client makes that client trust you for HTTPS — install it only on legacy boxes.

Full design: [DESIGN.md](./DESIGN.md). Unraid steps: [docs/UNRAID_INSTALL.md](./docs/UNRAID_INSTALL.md). Packaging: [PACKAGING.md](./PACKAGING.md).

## Version identity

| Where | How to read |
|---|---|
| Repo | [`VERSION`](./VERSION) file |
| Image label | `org.opencontainers.image.version` |
| Container env | `TLSBRIDGE_VERSION` |
| Appdata | `/config/VERSION` (written on each start) |
| Logs | `tlsbridge: TLS Bridge v0.1.0 starting` |
| Docker tag | Prefer `tlsbridge:0.1.0` (and optionally `:latest`) |

```bash
docker exec tlsbridge cat /etc/tlsbridge/VERSION
docker exec tlsbridge cat /config/VERSION
```

## Quick start (workstation)

```bash
docker compose up --build -d
./scripts/smoke_test.sh   # optional automated check
```

- Proxy: `http://127.0.0.1:3128`
- CA download: `http://127.0.0.1:8089/ca.pem`

```bash
curl -o /tmp/tlsbridge-ca.pem http://127.0.0.1:8089/ca.pem
curl -I --proxy http://127.0.0.1:3128 --cacert /tmp/tlsbridge-ca.pem https://example.com/
```

## Install on Unraid

See **[docs/UNRAID_INSTALL.md](./docs/UNRAID_INSTALL.md)** for full steps.

Short path until Community Apps is published:

1. Build or `docker load` image tagged `tlsbridge:0.1.0`.
2. Copy `templates/tlsbridge.xml` → `/boot/config/plugins/dockerMan/templates-user/my-tlsbridge.xml`.
3. Set `<Repository>` to `tlsbridge:0.1.0`.
4. Add Container from that template; map appdata to `/mnt/user/appdata/tlsbridge`.
5. Start; download CA from `http://UNRAID_IP:8089/ca.pem`.

## Legacy client setup

Use the **bridge host LAN IP** (Unraid or workstation), not `127.0.0.1`, from VMs/other machines.

### Fedora 14 (validated)

Fedora 14 does **not** have `update-ca-trust` / `ca-trust/source/anchors/`.

```bash
curl -o /tmp/tlsbridge-ca.pem http://BRIDGE_IP:8089/ca.pem

export http_proxy=http://BRIDGE_IP:3128
export https_proxy=http://BRIDGE_IP:3128
export no_proxy=localhost,127.0.0.1,BRIDGE_IP

# Per-command (always works):
curl -I --cacert /tmp/tlsbridge-ca.pem https://example.com/

# Session-wide for OpenSSL/curl:
export SSL_CERT_FILE=/tmp/tlsbridge-ca.pem
export CURL_CA_BUNDLE=/tmp/tlsbridge-ca.pem
curl -I https://example.com/
```

Optional system-wide OpenSSL trust (backs up first):

```bash
cp /etc/pki/tls/certs/ca-bundle.crt /etc/pki/tls/certs/ca-bundle.crt.bak
cat /tmp/tlsbridge-ca.pem >> /etc/pki/tls/certs/ca-bundle.crt
```

yum:

```ini
# /etc/yum.conf
proxy=http://BRIDGE_IP:3128
sslcacert=/tmp/tlsbridge-ca.pem
```

Without trusting the Bridge CA, curl reports: `Peer certificate cannot be authenticated with known CA certificates` (curl 60). The CONNECT to the proxy still succeeds; pass `--cacert` or set `SSL_CERT_FILE`.

### Newer Fedora / RHEL (15+)

```bash
curl -o tlsbridge-ca.pem http://BRIDGE_IP:8089/ca.pem
cp tlsbridge-ca.pem /etc/pki/ca-trust/source/anchors/
update-ca-trust

export http_proxy=http://BRIDGE_IP:3128
export https_proxy=http://BRIDGE_IP:3128
```

### Windows XP / 7 / 8 / Server 2008 / 2012

1. Download `http://BRIDGE_IP:8089/ca.pem` (rename to `.crt` if needed).
2. Install into **Trusted Root Certification Authorities** (user or machine store).
3. Set system/IE proxy to `BRIDGE_IP` port `3128` (Internet Options → Connections → LAN settings).
4. For CLI tools that support it, set `HTTP_PROXY` / `HTTPS_PROXY` the same way.

Windows XP: use IE 8 (or another TLS 1.0–capable client) with the proxy + CA installed.

## Configuration (environment)

| Variable | Default | Meaning |
|---|---|---|
| `TLSBRIDGE_VERSION` | from image | Version string (informational) |
| `PROXY_PORT` | `3128` | Proxy listen port |
| `CA_HTTP_PORT` | `8089` | CA download HTTP port |
| `ENABLE_CA_HTTP` | `true` | Serve `ca.pem` on `CA_HTTP_PORT` |
| `ALLOWED_CLIENTS` | RFC1918 CIDRs | Who may use the proxy |
| `CACHE_SIZE_MB` | `0` | `0` = no disk cache |
| `CA_CN` / `CA_ORG` / `CA_COUNTRY` | TLSBridge defaults | Bridge CA subject |
| `REGENERATE_CA` | `false` | Force new CA (breaks old trust) |
| `PRESERVE_SQUID_CONF` | `false` | Keep manual `/config/squid.conf` |
| `TZ` | `UTC` | Timezone |

## Repository layout

| Path | Purpose |
|---|---|
| `VERSION` / `CHANGELOG.md` | Release identity |
| `DESIGN.md` | Architecture |
| `docs/UNRAID_INSTALL.md` | Unraid install guide |
| `PACKAGING.md` | Community Apps plan |
| `Dockerfile` | Squid-openssl image |
| `docker-compose.yml` | Local run |
| `config/` | Squid + OpenSSL templates |
| `scripts/` | Entrypoint, CA HTTP, smoke tests |
| `templates/tlsbridge.xml` | Unraid Docker template |
| `ca_profile.xml` | CA repository profile |

## Tests

- Automated smoke: `./scripts/smoke_test.sh`
- Manual: Fedora 14 VM HTTPS via proxy with Bridge CA (**validated for v0.1.0**)
- Windows XP/7/8/2008/2012: pending operator validation

## Publishing (GitHub + Community Apps)

1. Push this repo to GitHub; replace `YOUR_GITHUB_USERNAME` in template/profile/Dockerfile labels.
2. Build/push `ghcr.io/<user>/tlsbridge:0.1.0` and `:latest` (workflow included).
3. Submit to Unraid Community Apps when ready ([PACKAGING.md](./PACKAGING.md)).

## License

**GPL-3.0-or-later** (see [LICENSE](./LICENSE)), aligning with Squid (GPL) shipped in the image.
