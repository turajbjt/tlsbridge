# Unraid Community Apps — packaging

How to list **TLS Bridge** in Community Apps (CA). For day-to-day Unraid install, use [docs/UNRAID_INSTALL.md](./docs/UNRAID_INSTALL.md).

References: [CA repository XML](https://ca.unraid.net/submit/help/repository-xml), [builders](https://ca.unraid.net/submit/help/builders), [XML fields](https://ca.unraid.net/submit/help/xml-field-reference).

## What CA needs

| Piece | Location |
|---|---|
| Public git repo | https://github.com/turajbjt/tlsbridge |
| `ca_profile.xml` | repo root |
| Template XML | `templates/tlsbridge.xml` |
| Icon | `icon.svg` (linked from profile/template) |
| Public image | `ghcr.io/turajbjt/tlsbridge:0.1.0` (+ `:latest`) |

Templates are **not** the image. Publish both GHCR and the git repo.

## Flow

```text
GitHub repo (Dockerfile + templates + ca_profile.xml)
        │ CI on tag/main
        ▼
ghcr.io/turajbjt/tlsbridge
        │ <Repository> in template
        ▼
ca.unraid.net/submit/new  →  Validate → Scan → Review
```

## Submission checklist

- [ ] Repo is public
- [ ] GHCR package visibility is **Public**
- [ ] Template `<Repository>` points at `ghcr.io/turajbjt/tlsbridge:0.1.0`
- [ ] Icon is custom (not a CA starter placeholder)
- [ ] Overview discloses MITM / LAN-only / CA trust
- [ ] Support URL works (GitHub Issues)
- [ ] Validate + Scan at https://ca.unraid.net/submit/new
- [ ] Manual test on Unraid: install → CA → Fedora 12–17 (or EL5–6) curl via proxy

## Local test without CA

Copy `templates/tlsbridge.xml` → `/boot/config/plugins/dockerMan/templates-user/my-tlsbridge.xml`, then **Docker → Add Container**.
