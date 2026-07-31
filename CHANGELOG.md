# Changelog

All notable changes to TLS Bridge are documented here.

Format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).
Versioning follows [SemVer](https://semver.org/).

## [0.1.0] — 2026-07-31

First installable MVP.

### Added
- Squid forward proxy with `ssl_bump` (MITM) for legacy TLS 1.0 clients
- Auto-generated persistent Bridge CA under `/config/ca/`
- Inbound TLS 1.0/1.1 via OpenSSL legacy config + Squid `tls-min-version=1.0`
- Outbound TLS 1.2+ via `tls_outgoing_options min-version=1.2`
- CA download HTTP endpoint on port `8089` (`/ca.pem`)
- Unraid Docker template (`templates/tlsbridge.xml`) and `ca_profile.xml`
- Docker Compose, smoke test, and GHCR build workflow
- Client docs: Windows / Fedora / RHEL matrices — see `docs/COMPATIBILITY.md`
- `SECURITY.md` and streamlined Unraid install docs aimed at GHCR + template install

### Fixed
- Unraid template XML: broken `</WebUI>` closing tag (template would not parse)
- Entrypoint: clean shutdown of Squid and CA HTTP helper on SIGTERM/SIGINT
- Placeholders updated to `ghcr.io/turajbjt/tlsbridge` / `github.com/turajbjt/tlsbridge`

### Validated
- Fedora 44 host: compose + smoke test + curl via proxy
- Fedora 14 VM: HTTPS through bridge with `--cacert` / `SSL_CERT_FILE` → HTTP 200

### Notes
- Normal LAN devices are unaffected unless they set this proxy or install the Bridge CA
- Do not publish ports `3128` / `8089` to the internet; stop the container when unused
