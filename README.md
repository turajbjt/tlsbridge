# TLS Bridge

**Version:** [0.1.0](./VERSION) · [Changelog](./CHANGELOG.md) · License: [GPL-3.0-or-later](./LICENSE)

Forward HTTPS proxy (Squid **ssl_bump**) so **legacy clients** that only speak **TLS 1.0** can reach sites that require **TLS 1.2+**.

```text
Legacy client  --TLS 1.0-->  TLS Bridge  --TLS 1.2+-->  Internet
```

Built for **Unraid** (Docker / Community Apps) and any Docker host. Image: `ghcr.io/turajbjt/tlsbridge:0.1.0`

> **Status:** v0.1.0 MVP — validated on Fedora 44 (host) and **Fedora 14** through the bridge. Full OS matrix: [docs/COMPATIBILITY.md](./docs/COMPATIBILITY.md).

## Security (read this)

- This **decrypts HTTPS** for traffic that uses the proxy. Only use it for systems you control.
- Default allowlist is **RFC1918** private ranges. **Never** expose ports `3128` or `8089` to the public internet.
- Other devices are unaffected unless they set this proxy **or** install the Bridge CA.
- Stop the container when you do not need it.
- More detail: [SECURITY.md](./SECURITY.md).

## Quick start (any Docker host)

```bash
docker compose up --build -d
# optional: ./scripts/smoke_test.sh
```

| Endpoint | URL |
|---|---|
| Proxy | `http://127.0.0.1:3128` |
| CA download | `http://127.0.0.1:8089/ca.pem` |

```bash
curl -o /tmp/tlsbridge-ca.pem http://127.0.0.1:8089/ca.pem
curl -I --proxy http://127.0.0.1:3128 --cacert /tmp/tlsbridge-ca.pem https://example.com/
```

From VMs / other machines, use the **host LAN IP**, not `127.0.0.1`.

## Install on Unraid (simplest)

Once the GHCR image is public:

1. Copy [`templates/tlsbridge.xml`](./templates/tlsbridge.xml) to Unraid:
   `/boot/config/plugins/dockerMan/templates-user/my-tlsbridge.xml`
2. **Docker → Add Container → Template → tlsbridge**
3. Confirm appdata `/mnt/user/appdata/tlsbridge`, ports `3128` / `8089`, then Apply
4. Download CA: `http://UNRAID_IP:8089/ca.pem`

Full steps (GHCR pull, local build, Community Apps): **[docs/UNRAID_INSTALL.md](./docs/UNRAID_INSTALL.md)**.

## Legacy client setup

Which OSes need this, and how to trust the CA: **[docs/COMPATIBILITY.md](./docs/COMPATIBILITY.md)**.

**Short version — Fedora 12–17 / EL5–6** (validated on Fedora 14; no `update-ca-trust`):

```bash
curl -o /tmp/tlsbridge-ca.pem http://BRIDGE_IP:8089/ca.pem
export http_proxy=http://BRIDGE_IP:3128 https_proxy=http://BRIDGE_IP:3128
export SSL_CERT_FILE=/tmp/tlsbridge-ca.pem CURL_CA_BUNDLE=/tmp/tlsbridge-ca.pem
curl -I https://example.com/
```

**Windows XP / Server 2003 / Vista / Server 2008** (and Win7 / 2008 R2 with TLS 1.2 off): install `ca.pem` into **Trusted Root Certification Authorities**, set IE/system proxy to `BRIDGE_IP:3128`. Prefer IE 8 on XP (Schannel).

## Configuration

| Variable | Default | Meaning |
|---|---|---|
| `PROXY_PORT` | `3128` | Proxy listen port |
| `CA_HTTP_PORT` | `8089` | CA download HTTP port |
| `ENABLE_CA_HTTP` | `true` | Serve `ca.pem` |
| `ALLOWED_CLIENTS` | RFC1918 CIDRs | Who may use the proxy |
| `CACHE_SIZE_MB` | `0` | `0` = no disk cache |
| `CA_CN` / `CA_ORG` / `CA_COUNTRY` | TLSBridge defaults | Bridge CA subject |
| `REGENERATE_CA` | `false` | Force new CA (breaks old trust) |
| `PRESERVE_SQUID_CONF` | `false` | Keep manual `/config/squid.conf` |
| `TZ` | `UTC` | Timezone |

Version identity: file [`VERSION`](./VERSION), image label `org.opencontainers.image.version`, env `TLSBRIDGE_VERSION`, `/config/VERSION` in appdata.

## Docs

| Doc | Purpose |
|---|---|
| [docs/UNRAID_INSTALL.md](./docs/UNRAID_INSTALL.md) | Unraid install |
| [docs/COMPATIBILITY.md](./docs/COMPATIBILITY.md) | Windows / Fedora / RHEL matrices |
| [SECURITY.md](./SECURITY.md) | Threat model & warnings |
| [DESIGN.md](./DESIGN.md) | Architecture |
| [PACKAGING.md](./PACKAGING.md) | Community Apps submission |
| [docs/DECISIONS.md](./docs/DECISIONS.md) | MVP product decisions |
| [CHANGELOG.md](./CHANGELOG.md) | Release notes |

## Publishing checklist

1. Make this GitHub repo **public**
2. Push `main` (or tag `v0.1.0`) so [`.github/workflows/build-push.yml`](./.github/workflows/build-push.yml) publishes `ghcr.io/turajbjt/tlsbridge`
3. In GitHub → Packages → **tlsbridge** → Package settings → set visibility to **Public**
4. Install on Unraid via the template (above)
5. Optional: submit to Community Apps ([PACKAGING.md](./PACKAGING.md))

## License

**GPL-3.0-or-later** — aligns with Squid (GPL) shipped in the image.
