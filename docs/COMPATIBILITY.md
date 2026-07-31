# Client compatibility — when TLS Bridge helps

TLS Bridge is for clients that can speak **TLS 1.0** (or TLS 1.1) to the proxy, but **cannot complete a modern HTTPS handshake** to origins that require **TLS 1.2+**.

Authoritative checks on any box:

```bash
# OpenSSL / curl stack (Linux)
openssl version
openssl s_client -tls1_2 -connect example.com:443 </dev/null

# Windows (PowerShell / registry) — see Microsoft Schannel docs below
```

If the OS TLS library already negotiates TLS 1.2 to `example.com`, you usually **do not** need this bridge (you may still need it if a specific app is stuck on an old SSL stack).

---

## Windows (Schannel / Internet Explorer / many .NET apps)

Windows HTTPS for IE, WinHTTP, and many native apps uses **Schannel**. Browsers with their **own** TLS stack (some Chrome/Firefox builds) may speak TLS 1.2 even when Schannel cannot — this matrix is about **OS/Schannel**.

### No TLS 1.2 in Schannel (bridge is the right tool)

| Product | Notes |
|---|---|
| **Windows XP** (all service packs) | TLS 1.0 max. Never received official Schannel TLS 1.2. |
| **Windows XP Embedded / Embedded Standard 2009** | XP-era Schannel; TLS 1.2 only if a late embedded update was applied (see below). |
| **Windows Embedded POSReady 2009** | Same family; TLS 1.1/1.2 only with [KB4019276](https://support.microsoft.com/help/4019276)-class updates + registry enable. |
| **Windows Server 2003 / 2003 R2** | TLS 1.0 max. No Schannel TLS 1.1/1.2. |
| **Windows Vista** (without backported update) | Stock Schannel: no usable TLS 1.2. A Server 2008 SP2-era update can be forced onto some Vista installs but cipher coverage is poor; treat as bridge candidates. |
| **Windows Server 2008** (not R2), stock | No TLS 1.2 until [KB4019276](https://support.microsoft.com/help/4019276) (or equivalent) **and** registry enable of TLS 1.2. Unpatched → bridge. |

### TLS 1.2 exists but often disabled / incomplete (bridge still useful)

| Product | Notes |
|---|---|
| **Windows Server 2008 SP2 + KB4019276** | TLS 1.1/1.2 can be enabled via registry; limited cipher suites — many modern sites still fail. Bridge is a practical fallback. |
| **Windows Embedded Standard / POSReady 2009 + TLS update** | Same as above. |
| **Windows 7** | Schannel supports TLS 1.2 but it was **disabled by default** on many installs until updates/policy enable it (IE Advanced settings / registry / [KB3140245](https://support.microsoft.com/help/3140245)-era guidance). Unpatched or “TLS 1.2 off” → bridge. |
| **Windows Server 2008 R2** | Same story as Windows 7. |

### TLS 1.2 available and enabled by default (usually do **not** need the bridge)

| Product | Notes |
|---|---|
| **Windows 8 / 8.1** | TLS 1.2 on by default in Schannel. |
| **Windows Server 2012 / 2012 R2** | TLS 1.2 on by default. |
| **Windows 10 / 11 / Server 2016+** | Modern TLS; not the target audience. |

**Corrected vs early project notes:** Windows **8** and **Server 2012** were listed as targets earlier; they generally **already speak TLS 1.2**. Prefer XP, Server 2003, Vista, Server 2008, and unpatched Win7 / 2008 R2.

### Windows Bridge CA install (all versions above that use the proxy)

1. Download `http://BRIDGE_IP:8089/ca.pem` (save as `.crt` if the wizard prefers it).
2. Install into **Trusted Root Certification Authorities** (Local Computer store when possible).
3. Set LAN proxy to `BRIDGE_IP:3128` (IE → Internet Options → Connections → LAN settings), or set `HTTP_PROXY` / `HTTPS_PROXY` for tools that honor them.
4. On XP, use **IE 8** (or another Schannel client). Some third-party browsers ignore Schannel.

---

## Fedora (and close relatives)

OpenSSL added real **TLS 1.2** in **OpenSSL 1.0.1** (March 2012). Fedora releases that stayed on the **1.0.0** line cannot complete modern HTTPS with `curl`/`yum` against TLS-1.2-only origins.

### Quick test

```bash
openssl version
# OpenSSL 1.0.0…  → no TLS 1.2 → use TLS Bridge
# OpenSSL 1.0.1… or newer → usually no bridge needed for protocol
```

### Fedora releases that typically **need** the bridge (stock OpenSSL 1.0.0)

| Releases | Why |
|---|---|
| **Fedora 12 – 17** | Shipped/updated on OpenSSL **1.0.0.x** (no TLS 1.2). **Fedora 14 validated** with this project. Fedora 17 even reverted an early 1.0.1 attempt and continued on 1.0.0. |
| **Fedora 11 and older** | OpenSSL 0.9.8 / early 1.0.0 — TLS 1.0-era; same bridge use case if the box must reach HTTPS archives. |

### Fedora releases that typically **do not** need the bridge for TLS version

| Releases | Why |
|---|---|
| **Fedora 18+** (verify with `openssl version`) | Generally OpenSSL **1.0.1+** with TLS 1.2. Confirm on the box; do not assume every spin/container image is stock. |
| **Fedora 19+** | TLS 1.2 + modern ca-trust tooling. |

### RHEL / CentOS / Scientific Linux (same OpenSSL story)

| Family | Typical TLS 1.2? | Notes |
|---|---|---|
| **RHEL/CentOS/SL 5** | No (stock) | Treat like pre-1.0.1 OpenSSL; use bridge for modern HTTPS. |
| **RHEL/CentOS/SL 6** | Yes after OpenSSL 1.0.1 updates | Unpatched early 6.x may still lack TLS 1.2 — check `openssl version`. |
| **RHEL/CentOS 7+** | Yes | Bridge not needed for protocol. |

### Bridge CA install on Fedora / RHEL — which commands?

`update-ca-trust` and `/etc/pki/ca-trust/source/anchors/` arrived with **Shared System Certificates** in **Fedora 19** / **RHEL 7**. Older releases **do not** have that path (Fedora 14 shows `No such file or directory` / `Command not found`).

| OS | How to trust Bridge CA |
|---|---|
| **Fedora ≤ 18**, **RHEL/CentOS ≤ 6** (typical bridge users) | Use **`--cacert`**, `SSL_CERT_FILE` / `CURL_CA_BUNDLE`, optional append to `/etc/pki/tls/certs/ca-bundle.crt`, and yum `sslcacert=` — see README. |
| **Fedora ≥ 19**, **RHEL/CentOS ≥ 7** | `cp ca.pem /etc/pki/ca-trust/source/anchors/` then `update-ca-trust` (only relevant if you still point these at the bridge for some reason). |

---

## References

- Microsoft: [SSL/TLS support by Windows version (Schannel)](https://learn.microsoft.com/en-us/windows/win32/secauthn/protocols-in-tls-ssl--schannel-ssp-)
- Microsoft: [KB4019276 — TLS 1.1/1.2 for Server 2008 SP2 / Embedded 2009](https://support.microsoft.com/help/4019276)
- OpenSSL: TLS 1.2 added in **1.0.1**
- Fedora: [Shared System Certificates / update-ca-trust (F19)](https://fedoraproject.org/wiki/Features/SharedSystemCertificates)
