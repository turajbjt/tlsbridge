# Unraid Community Apps — Packaging Plan

This document describes how to publish **TLS Bridge** so Unraid 7.3.x users can install it from Community Apps (CA).

Reference: [CA repository XML](https://ca.unraid.net/submit/help/repository-xml), [builders guide](https://ca.unraid.net/submit/help/builders), [ca_profile.xml](https://ca.unraid.net/submit/help/repository-info-xml), [XML field reference](https://ca.unraid.net/submit/help/xml-field-reference).

---

## 1. How Unraid Docker templates work

When a user installs an app from CA (or Docker → Add Container → Template):

1. Unraid loads a **Container template XML** (from CA feed or `/boot/config/plugins/dockerMan/templates-user/`).
2. The Unraid UI renders `<Config>` entries as form fields (ports, paths, variables, devices).
3. On Apply, Docker Man runs roughly:

   ```text
   docker run ... \
     --name <Name> \
     --net <Network> \
     -p HostPort:ContainerPort \
     -v HostPath:ContainerPath \
     -e KEY=value \
     <Repository>
   ```

4. Settings are saved back as user template XML on the USB flash (`templates-user`).

Templates are **not** the image. You must publish:

- A **container image** (GHCR / Docker Hub), and
- A **public Git repo** with template XML + `ca_profile.xml` for CA scanning.

---

## 2. Files required for CA listing

Minimum CA-ready repository layout:

```text
unraid_tlsbridge/
  README.md
  LICENSE
  icon.svg                 # real icon (starter placeholders are rejected)
  ca_profile.xml           # required; non-empty <Profile>
  templates/
    tlsbridge.xml          # one XML per Docker app
  # image build context (this repo can also hold Dockerfile)
  Dockerfile
  ...
```

| File | Role |
|---|---|
| `ca_profile.xml` | Maintainer/repo profile; submission blocked if missing/empty Profile |
| `templates/*.xml` | App install form + image reference |
| `icon.svg` (or PNG URL) | Shown in CA; linked from profile and/or template |
| Public git host | GitHub or GitLab; repo must be public, not archived |

Optional but recommended on the template:

- `<Support>` — Unraid forum thread or GitHub Issues
- `<Project>` — source repo URL
- `<TemplateURL>` — raw GitHub/GitLab URL to the XML (identity for updates)
- `<Category>` — e.g. `Network:Proxy Tools:Utilities`
- `<Overview>` / `<Description>` — what moderators and users read
- Security callouts in Overview (MITM, LAN-only)

---

## 3. Suggested publish topology

```text
┌─────────────────────────────┐
│ GitHub/GitLab repo          │
│  - Dockerfile + configs     │
│  - templates/tlsbridge.xml  │
│  - ca_profile.xml           │
└────────────┬────────────────┘
             │ CI build/push
             ▼
┌─────────────────────────────┐
│ GHCR or Docker Hub          │
│  ghcr.io/<user>/tlsbridge   │
└────────────┬────────────────┘
             │ <Repository> tag in XML
             ▼
┌─────────────────────────────┐
│ Community Apps submit       │
│  ca.unraid.net/submit/new   │
│  Validate → Scan → Review   │
└─────────────────────────────┘
```

**Recommendation:**

- Image: `ghcr.io/<you>/tlsbridge:latest` + semver tags (`0.1.0`)
- Templates repo: same git repo (template-first + app-first combined)
- CI: GitHub Actions / GitLab CI builds multi-arch when ready

Until the image is on a public registry, local Unraid installs should use Repository `tlsbridge:0.1.0` (see [docs/UNRAID_INSTALL.md](./docs/UNRAID_INSTALL.md)).

**Recommendation:**

- Image tags: `tlsbridge:0.1.0` locally; `ghcr.io/<you>/tlsbridge:0.1.0` + `:latest` when published
- Templates repo: same git repo
- CI: GitHub Actions builds/pushes on tag `v*`

---

## 4. Template UI fields

| UI label | Type | Container target | Default (host) | Notes |
|---|---|---|---|---|
| Proxy Port | Port | `3128` | `3128` | LAN clients point here |
| CA Download Port | Port | `8089` | `8089` | CA PEM download only |
| Appdata | Path | `/config` | `/mnt/user/appdata/tlsbridge` | CA, conf, logs, VERSION |
| Allowed Clients | Variable | `ALLOWED_CLIENTS` | RFC1918 CIDRs | CIDR allowlist |
| App Version | Variable | `TLSBRIDGE_VERSION` | `0.1.0` | Informational |
| Enable SSL Bump | Variable | `ENABLE_SSL_BUMP` | `true` | Must stay true for TLS 1.0 |
| Cache Size MB | Variable | `CACHE_SIZE_MB` | `0` | 0 disables disk cache |
| Network Type | Network | — | `bridge` | Do not use host for MVP |
| Privileged | Privileged | — | `false` | |

---

## 5. Template / profile files

- [templates/tlsbridge.xml](./templates/tlsbridge.xml) — defaults to local `tlsbridge:0.1.0`
- [ca_profile.xml](./ca_profile.xml) — repository profile
- [docs/UNRAID_INSTALL.md](./docs/UNRAID_INSTALL.md) — operator install guide

---

## 6. Submission checklist

- [ ] Replace all `YOUR_GITHUB_USERNAME` placeholders
- [ ] Publish image tag `0.1.0` (and `latest`)
- [ ] Point template `<Repository>` at GHCR image
- [ ] Icon is custom (not CA starter placeholder)
- [ ] Overview discloses MITM / LAN-only / CA trust requirements
- [ ] Support link works
- [ ] Run Validate + Scan at https://ca.unraid.net/submit/new
- [ ] Manual test on Unraid 7.3.2: install → CA → Fedora 14 curl via proxy

---

## 7. Local testing without Community Apps

1. Copy `templates/tlsbridge.xml` to `/boot/config/plugins/dockerMan/templates-user/my-tlsbridge.xml`, or
2. Docker → Add Container → fill fields to match the template, or
3. `docker compose up --build -d` on any Docker host (including a workstation) for functional testing.
