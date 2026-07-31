# TLS Bridge — Architecture Design

**Target platform:** Unraid 7.3.2 via Community Apps (Docker)  
**Problem:** Legacy OSes speak at most TLS 1.0 (sometimes TLS 1.1) via stock TLS libraries — e.g. Windows XP / Server 2003 Schannel, stock Vista / Server 2008, unpatched Windows 7 / Server 2008 R2, and Fedora 12–17 (OpenSSL 1.0.0). Many archive mirrors and HTTPS sites require TLS 1.2+. Those clients cannot complete the handshake. See [docs/COMPATIBILITY.md](./docs/COMPATIBILITY.md).

**Goal:** An Unraid-hosted bridge that accepts weak TLS from legacy clients and re-encrypts outbound with modern TLS 1.2/1.3.

---

## 1. Recommended approach

### Options compared

| Approach | How it works | Fits yum/wget/curl? | Arbitrary sites? | Ops burden |
|---|---|---|---|---|
| **A. Forward HTTPS proxy + SSL bump (MITM)** | Client sets `HTTP_PROXY`/`HTTPS_PROXY`. Proxy intercepts CONNECT, presents a forged cert signed by a local CA, fetches origin with modern TLS. | Excellent (env vars / tool flags) | Yes | Medium (CA trust on every client) |
| **B. Reverse proxy per host** | Client hits `https://archives.local/` (or DNS override). Proxy terminates weak TLS, proxies to real origin with strong TLS. | Good for fixed mirrors | No (one vhost/upstream each) | Low for few hosts |
| **C. Transparent proxy** | iptables/nft REDIRECT or TPROXY to Squid; no client proxy config. | Works if DNS still points at real names | Yes | High (needs host net / privileges; fragile) |
| **D. stunnel / single-port tunnel** | Fixed local port ↔ one remote HTTPS endpoint. | Only for that one host:port | No | Very low |

### Primary recommendation: **Forward proxy with SSL bumping (Option A)**

**Primary stack: Squid with `ssl_bump`**, packaged as a Docker container for Unraid.

**Why this fits the stated goals**

1. **Use case (a) — general web download:** yum/dnf/apt/wget/curl on old OSes already support HTTP proxies. Setting `http_proxy` / `https_proxy` (or `/etc/yum.conf` `proxy=`) is the least invasive change on dozens of legacy boxes.
2. **Use case (b) — archive mirrors:** Still works. Point the package manager at the real HTTPS URL *through* the proxy; no per-mirror reverse-proxy config. Optionally add Option B later for clients that cannot set a proxy.
3. **TLS bumping is the actual requirement:** The client must believe it is talking HTTPS to the destination (SNI + cert hostname). Only MITM (ssl_bump / similar) satisfies that for arbitrary destinations.
4. **Unraid ops:** One container, one published port (3128), one appdata volume for CA + cache + config. No privileged transparent redirect required for MVP.

### When reverse-proxy-per-host (Option B) is better

Prefer nginx (or Caddy/HAProxy) reverse proxy when:

- Only a **small, known set** of hosts matter (e.g. `archives.fedoraproject.org`, one GitHub release CDN).
- Legacy clients **cannot** configure a proxy (hardcoded URLs, broken proxy support).
- You want to avoid teaching every client to trust a MITM CA *and* set proxy env vars — though they still must trust *some* cert (either your reverse-proxy cert or a MITM CA).

**Design choice for this project:** ship **Squid ssl_bump as MVP**; document **optional nginx “archive mirror” mode** as a nice-to-have second service or second template.

### Why not the alternatives as primary

- **Transparent proxy:** Needs `network_mode: host` or `NET_ADMIN` + careful routing; breaks Unraid’s simple CA mental model; harder to secure.
- **stunnel alone:** Excellent for one endpoint; poor for “download anything from the web.”
- **mitmproxy:** Great for debugging; heavier runtime (Python), less ideal as always-on Unraid appliance.
- **Custom Go/Caddy:** More control, more code to maintain; defer until Squid gaps appear.
- **nginx alone as forward proxy:** nginx is weak as a general CONNECT + dynamic MITM CA factory; Squid owns that niche.

---

## 2. TLS versions on each leg

```
 Legacy client                    TLS Bridge (Squid)                 Origin
┌──────────────┐   TLS 1.0       ┌──────────────────┐   TLS 1.2+   ┌──────────┐
│ Legacy client│ ──────────────► │ Terminate        │ ───────────► │ mirror / │
│ (TLS ≤ 1.0)  │   (allow TLS1.0/ │ (ssl_bump)       │  modern      │ CDN      │
│ Win XP, F14… │    TLS1.1)       │ Re-encrypt out   │  OpenSSL     │          │
└──────────────┘                 └──────────────────┘              └──────────┘
        ▲                                  │
        │     forged cert (SNI-based)      │
        └──────────────────────────────────┘
              signed by Bridge CA
```

| Leg | Protocol policy | Implementation notes |
|---|---|---|
| **Inbound (client → bridge)** | Allow TLS 1.0; ideally SSL 3.0 + TLS 1.1 too | Modern OpenSSL defaults to `MinProtocol=TLSv1.2`. Container must set a **legacy OpenSSL config** (`MinProtocol=TLSv1`, `CipherString=DEFAULT:@SECLEVEL=0`) for the Squid process only. |
| **Outbound (bridge → origin)** | Require TLS 1.2+ (prefer 1.3) | Separate SSL context / default system OpenSSL settings for peer connections. Do **not** apply the legacy `OPENSSL_CONF` to outbound if avoidable; use Squid `sslproxy_*` / OpenSSL 3 provider split, or two configs. |
| **HTTP (non-TLS) to proxy** | Allowed for `http://` destinations | Squid classic forward proxy; no bump needed. |

**Practical Squid note:** Many distro Squid packages disable SSLv3 at compile time. MVP target: **TLS 1.0 + TLS 1.1 inbound**. Treat SSL 3.0 as best-effort / optional compile flag — document if unavailable.

**Cipher suites:** Legacy clients often need RSA + AES128-SHA / DES-CBC3-SHA era suites. `@SECLEVEL=0` on the inbound context is required on OpenSSL 3.x.

---

## 3. Certificate model

### Bridge CA (required for SSL bump)

1. On first container start, generate (if missing):
   - `ca.pem` / `ca.key` — long-lived local Certificate Authority
   - Optionally `dhparam.pem`
2. Squid `sslcrtd` / dynamic cert generation signs per-origin leaf certs using:
   - **CN / SAN** derived from CONNECT host or TLS SNI
   - Short validity (e.g. 1–7 days) to limit abuse if a leaf is leaked
3. **Every legacy client must trust `ca.pem`**:
   - RHEL/Fedora: copy to `/etc/pki/ca-trust/source/anchors/` → `update-ca-trust`
   - Debian/Ubuntu: `/usr/local/share/ca-certificates/` → `update-ca-certificates`
   - Or tool-specific: `SSL_CERT_FILE`, `curl --cacert`, yum `sslcacert=`

### Distribution UX (Unraid)

- Persist CA under appdata: `/mnt/user/appdata/tlsbridge/ca/`
- Expose read-only download of `ca.pem` via a tiny sidecar HTTP port (e.g. **8089**) serving only the CA file — **or** document “copy from Unraid shares.”
- Template UI: path to CA + “regenerate CA” toggle (dangerous; warn).

### SAN / SNI for arbitrary destinations

- Squid bump peek/splice/bump sequence:
  1. Client sends CONNECT `example.com:443`
  2. Squid peeks at ClientHello SNI when possible
  3. Issues leaf with that hostname in SAN
  4. Completes handshake with client using weak TLS
  5. Opens new TLS 1.2+ session to origin

IP-literal destinations and missing SNI are edge cases; document “hostname required.”

### Reverse-proxy mode certs (optional later)

- One cert (or ACME) for `archives.lan` hostnames; clients trust that cert or a private CA used to issue those host certs. No dynamic MITM for the open web.

---

## 4. DNS / routing — how clients find the bridge

### MVP (recommended): explicit proxy

On the legacy client:

```bash
export http_proxy=http://unraid.lan:3128
export https_proxy=http://unraid.lan:3128
export no_proxy=localhost,127.0.0.1,unraid.lan
```

yum example (`/etc/yum.conf`):

```ini
proxy=http://unraid.lan:3128
```

wget/curl:

```bash
wget --ca-certificate=/etc/pki/ca-trust/source/anchors/tlsbridge-ca.pem https://archives.fedoraproject.org/...
curl --proxy http://unraid.lan:3128 --cacert /path/to/ca.pem https://...
```

**Important:** The proxy URL itself is usually plain `http://host:3128` (CONNECT method). The *origin* URL remains `https://...`. Clients do **not** speak TLS to the proxy port for classic Squid HTTP proxy mode.

### Alternatives

| Method | Pros | Cons |
|---|---|---|
| **PAC file** | Central URL for browsers | Old CLI tools ignore PAC |
| **Static hosts + reverse proxy** | No proxy env | Per-host only; DNS hijack risk |
| **Transparent redirect** | Zero client config | Privileges, hard on Unraid, easy to MITM LAN by mistake |

**Recommendation:** Document explicit proxy + CA install as the supported path. Offer PAC later for browsers only.

---

## 5. Unraid-specific Docker layout

### Container

| Item | Recommendation |
|---|---|
| **Base image** | Debian bookworm-slim or Alpine — install Squid with SSL support (`squid-openssl` where available) |
| **Process** | Squid foreground; entrypoint generates CA + writes `squid.conf` from env |
| **User** | Prefer non-root with capabilities only if sslcrtd needs write to cert cache; otherwise root-in-container is common for Squid — document |
| **Network mode** | `bridge` (default). Publish `3128/tcp` (proxy), optional `8089/tcp` (CA download) |
| **Privileged** | **false**. No host network for MVP |
| **Volumes** | `/config` → `/mnt/user/appdata/tlsbridge` (CA, cert DB, squid.conf overrides, logs, cache optional) |
| **Resources** | Modest CPU; RAM depends on cache — default cache small or off for MVP |

### Ports

| Port | Purpose |
|---|---|
| `3128` | Squid forward proxy (HTTP CONNECT + bump) |
| `8089` | Optional static file server for `ca.pem` (HTTP, LAN-only) |

### Environment variables (template fields)

| Variable | Default | Meaning |
|---|---|---|
| `PROXY_PORT` | `3128` | Listen port inside container |
| `ALLOWED_CLIENTS` | RFC1918 CIDRs | Who may use the proxy |
| `CA_HTTP_PORT` / `ENABLE_CA_HTTP` | `8089` / `true` | CA PEM download |
| `CA_COUNTRY` / `CA_ORG` / `CA_CN` | `TLSBridge` | CA subject |
| `REGENERATE_CA` | `false` | Force new CA (breaks existing trust) |
| `CACHE_SIZE_MB` | `0` | 0 = no disk cache (simpler MVP) |
| `PRESERVE_SQUID_CONF` | `false` | Keep manual squid.conf |
| `TZ` | `UTC` | Timezone |

Inbound TLS 1.0 is always enabled (OpenSSL legacy conf + Squid `tls-min-version=1.0`). Outbound minimum is TLS 1.2 via `tls_outgoing_options`.

### Privilege / security posture on Unraid

- Bind proxy port to **LAN / VLAN interface only** if Unraid Docker supports custom binds; otherwise firewall the port.
- Do **not** publish `3128` to the internet (CGNAT/WAN port-forward).
- Consider a dedicated Docker network / VLAN for legacy machines only.

---

## 6. Security warnings (must surface in UI + README)

1. **This is intentional MITM.** Anyone who can use the proxy and whose traffic is bumped can have their HTTPS decrypted by the bridge operator (you). Treat the host as sensitive.
2. **Anyone allowed to use the open proxy can browse the web as your Unraid public IP** — open proxies get abused for spam/abuse. **Default-deny by client IP/CIDR.**
3. **Installing the Bridge CA on a client means that client trusts you for all HTTPS.** Limit CA install to machines that need it; never install on daily-driver laptops casually.
4. **Legacy TLS on the LAN** is weak against passive attackers on the same segment. Isolate legacy clients on a restricted VLAN if possible.
5. **Legal / ToS:** Intercepting TLS may violate policies for some destinations; use for your own systems/archives.
6. **Not a VPN substitute** and not an anonymity tool.

---

## 7. Tech stack decision (summary)

| Role | Choice | Rationale |
|---|---|---|
| **Primary** | **Squid + ssl_bump + OpenSSL legacy inbound conf** | Mature CONNECT + dynamic cert; Unraid-friendly single daemon |
| **CA lifecycle** | Entrypoint shell + openssl CLI | Simple, auditable, no extra service |
| **Optional CA HTTP** | `busybox httpd` / `nginx:alpine` snippet / Python http.server | Tiny; only serves `ca.pem` |
| **Secondary (later)** | nginx reverse proxy for named archive hosts | Simpler mental model for fixed mirrors; can share same CA |
| **Rejected for MVP** | mitmproxy, custom Go, transparent TPROXY, stunnel-only | Wrong complexity / scope tradeoff |

### Tradeoffs accepted

- Squid config is finicky; we ship a **known-good starter** and limited env surface.
- Distro Squid builds vary (`--with-openssl`); image must pin a base where ssl_bump works.
- OpenSSL 3 “legacy” settings are global-process traps — entrypoint must carefully scope inbound vs outbound.

---

## 8. MVP vs nice-to-haves

### MVP

- [x] Docker image with Squid ssl_bump working
- [x] Auto-generate and persist Bridge CA
- [x] Inbound TLS 1.0 (+ 1.1) for bumped sessions (OpenSSL conf + `tls-min-version=1.0`)
- [x] Outbound TLS 1.2+
- [x] Client IP allowlist (RFC1918 default)
- [x] Unraid CA template XML + appdata path
- [x] README: install CA on legacy Fedora/Windows + set proxy ([docs/COMPATIBILITY.md](./docs/COMPATIBILITY.md))
- [x] Starter `squid.conf` template
- [x] Healthcheck (`squidclient mgr:info`)
- [x] CA HTTP download on port 8089
- [x] Real-client validation (Fedora 14 curl via proxy — validated 2026-07-31)
- [ ] Windows XP / Server 2003 / Vista / Server 2008 / Win7·2008 R2 validation — operator

### Nice-to-haves

- [ ] PAC file generator
- [ ] nginx reverse-proxy companion for archive hostnames
- [ ] Web UI for allowlist / bump exceptions / access log viewer
- [ ] Disk cache for package mirrors
- [ ] SSL 3.0 support (custom OpenSSL build)
- [ ] Transparent mode docs + optional host-network template
- [ ] Prometheus metrics
- [ ] Multi-arch images (amd64/arm64)
- [ ] Automatic bump splice for pinning-sensitive hosts (banking, etc.)
- [ ] Community Apps icon + forum support thread

---

## 9. Packaging plan (Community Apps)

See [PACKAGING.md](./PACKAGING.md) for XML format, repo layout, and submission flow.

---

## 10. Alternatives matrix (quick reference)

If Squid ssl_bump proves unworkable on Unraid 7.3.2 (image size, OpenSSL policy, bugs):

1. **Fallback A:** `nginx` + OpenSSL legacy + **explicit upstream list** (archive-only product).
2. **Fallback B:** `mitmproxy` in reverse/regular mode with `--ssl-insecure` outbound and custom certs (heavier).
3. **Fallback C:** Small Go proxy using `crypto/tls` with `MinVersion: TLS10` on the server side and modern dialer outbound (most controllable long-term).

Document the pivot criteria: “cannot enable TLS 1.0 inbound with distro Squid within N days” → Fall back C.
