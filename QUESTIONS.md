# Decisions (locked for MVP)

Recorded from product owner answers (2026-07-31).

## Product
- [x] Primary UX: **explicit forward proxy** (Squid ssl_bump) first
- [x] TLS floor: **TLS 1.0** (not SSL 3.0)
- [x] First validation clients: Fedora 14, Windows XP, Windows Server 2008/2012, Windows 7/8
- [x] Destinations: general HTTPS (archives + arbitrary downloads)

## Security / network
- [x] Allowlist: **RFC1918 defaults**; open to any client on the operator’s LAN; container disabled when unused
- [x] Dedicated VLAN: optional / not required for MVP
- [x] Serve `ca.pem` over LAN HTTP on **8089** — yes; does not affect devices that do not fetch/install the CA or set the proxy

## Packaging
- [x] Image registry: **GHCR** (preferred) via GitHub
- [x] Git host: **GitHub**
- [x] License: **GPL-3.0-or-later** (aligns with Squid)
- [x] Versioning: `VERSION` file + image tags (`0.1.0`)

## Implementation
- [x] Permission to move scaffolding → working MVP image
- [x] Fedora 14 VM validation (curl via proxy + Bridge CA) — 2026-07-31
- [ ] Windows XP / 7 / 8 / 2008 / 2012 validation — operator
- [ ] Community Apps submission (after image publish)
