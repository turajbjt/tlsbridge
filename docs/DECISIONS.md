# Decisions (MVP)

Product decisions locked 2026-07-31. Compatibility detail lives in [COMPATIBILITY.md](./COMPATIBILITY.md).

## Product

- Explicit forward proxy (Squid ssl_bump) first; TLS floor TLS 1.0 (not SSL 3.0)
- Destinations: general HTTPS (archives + arbitrary downloads)
- Validation: Fedora 14 done; Windows XP/2003/Vista/2008 and Win7/2008 R2 (TLS 1.2 off) pending operator

## Security / network

- Allowlist: RFC1918 defaults; stop container when unused
- Serve `ca.pem` on LAN HTTP port 8089

## Packaging

- Registry: GHCR (`ghcr.io/turajbjt/tlsbridge`)
- Git host: GitHub (`turajbjt/tlsbridge`)
- License: GPL-3.0-or-later
- Versioning: `VERSION` file + image tags
