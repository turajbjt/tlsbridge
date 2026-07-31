# Install TLS Bridge on Unraid

App version: **[0.1.0](../VERSION)** · Image: `ghcr.io/turajbjt/tlsbridge:0.1.0`

## Simplest path (recommended)

Requires a **public** GHCR package (see [Publishing](#publishing-the-image) below).

### 1. Install the Unraid template

On Unraid (terminal or file manager), copy the template from this repo:

```bash
# Example: if you cloned the repo under /mnt/user/appdata/build/tlsbridge
cp /mnt/user/appdata/build/tlsbridge/templates/tlsbridge.xml \
  /boot/config/plugins/dockerMan/templates-user/my-tlsbridge.xml
```

Or download it directly:

```bash
curl -fsSL -o /boot/config/plugins/dockerMan/templates-user/my-tlsbridge.xml \
  https://raw.githubusercontent.com/turajbjt/tlsbridge/main/templates/tlsbridge.xml
```

### 2. Add the container

1. Unraid UI → **Docker → Add Container**
2. Select template **tlsbridge** (or **my-tlsbridge**)
3. Confirm defaults:
   - Repository: `ghcr.io/turajbjt/tlsbridge:0.1.0`
   - Proxy Port `3128`, CA Download Port `8089`
   - Appdata → `/mnt/user/appdata/tlsbridge`
   - Network: `bridge`, Privileged: **off**
4. Apply / Start

Unraid pulls the image from GHCR automatically.

### 3. Verify

```bash
docker logs tlsbridge
curl -I http://UNRAID_IP:8089/ca.pem
```

### 4. Clients

See [COMPATIBILITY.md](./COMPATIBILITY.md) and the [README](../README.md#legacy-client-setup).

### 5. When finished

**Stop/disable** the container so it is not left as an open LAN proxy.

---

## Alternative — local image (no GHCR)

If the package is not public yet, or you prefer an air-gapped build:

```bash
# On Unraid or a workstation
git clone https://github.com/turajbjt/tlsbridge.git
cd tlsbridge
docker build -t tlsbridge:0.1.0 -t tlsbridge:latest .

# If built on a workstation, transfer:
#   docker save tlsbridge:0.1.0 | gzip > tlsbridge-0.1.0.tar.gz
#   # copy to Unraid, then:
#   docker load < tlsbridge-0.1.0.tar.gz
```

Edit the template `<Repository>` to `tlsbridge:0.1.0`, then Add Container as above.

---

## Alternative — docker run

```bash
docker run -d --name tlsbridge --restart unless-stopped \
  -p 3128:3128 -p 8089:8089 \
  -v /mnt/user/appdata/tlsbridge:/config \
  -e ALLOWED_CLIENTS="10.0.0.0/8,172.16.0.0/12,192.168.0.0/16" \
  -e TZ=America/New_York \
  ghcr.io/turajbjt/tlsbridge:0.1.0
```

---

## Community Apps (after submit)

1. Repo public + GHCR image public + [ca_profile.xml](../ca_profile.xml) present
2. Submit at https://ca.unraid.net/submit/new
3. Users install from **Apps → TLS Bridge**

Details: [PACKAGING.md](../PACKAGING.md).

---

## Publishing the image

From a maintainer machine / GitHub:

1. Make **https://github.com/turajbjt/tlsbridge** public
2. Push to `main` or tag `v0.1.0` (workflow builds and pushes GHCR)
3. GitHub → Packages → **tlsbridge** → Package settings → **Change visibility → Public**

Until step 3, Unraid cannot pull `ghcr.io/turajbjt/tlsbridge` without a GitHub token.

---

## Ports

| Port | Use | Public internet? |
|---|---|---|
| `3128` | HTTP proxy (CONNECT + ssl_bump) | **Never** |
| `8089` | Download `ca.pem` only | **Never** (LAN OK) |
