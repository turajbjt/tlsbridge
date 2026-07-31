# Install TLS Bridge on Unraid 7.3.x

App version: see root [`VERSION`](./VERSION) (currently **0.1.0**).

## What you install

| Piece | Purpose |
|---|---|
| Docker image `tlsbridge` | Squid ssl_bump + CA HTTP |
| Template `templates/tlsbridge.xml` | Unraid Docker UI fields |
| Appdata `/mnt/user/appdata/tlsbridge` | Persistent CA, config, logs |

## Option A — Manual install (recommended until GHCR/CA publish)

### 1. Build or load the image on Unraid

**Build on Unraid** (Docker must be able to reach the build context):

```bash
# From a clone of this repo on the Unraid host (or via User Scripts)
cd /mnt/user/appdata/build/unraid_tlsbridge   # or wherever you cloned
docker build -t tlsbridge:0.1.0 -t tlsbridge:latest .
```

**Or build on a workstation and transfer:**

```bash
# On workstation
docker build -t tlsbridge:0.1.0 .
docker save tlsbridge:0.1.0 | gzip > tlsbridge-0.1.0.tar.gz

# Copy to Unraid, then:
docker load < tlsbridge-0.1.0.tar.gz
docker tag tlsbridge:0.1.0 tlsbridge:latest
```

### 2. Install the Unraid template

1. Copy `templates/tlsbridge.xml` to:
   `/boot/config/plugins/dockerMan/templates-user/my-tlsbridge.xml`
2. Edit the file: set `<Repository>` to `tlsbridge:0.1.0` (local) or your GHCR image once published.
3. In Unraid UI: **Docker → Add Container → Template → tlsbridge** (or “my-tlsbridge”).
4. Confirm:
   - Proxy Port host `3128` → container `3128`
   - CA Download Port host `8089` → container `8089`
   - Appdata → `/mnt/user/appdata/tlsbridge` → `/config`
   - Network: `bridge`
   - Privileged: **off**
5. Apply / Start.

### 3. Verify on Unraid

```bash
docker logs tlsbridge
# Should show version line and "Starting Squid"

curl -I http://UNRAID_IP:8089/ca.pem
# From a client with CA + proxy:
curl -I --proxy http://UNRAID_IP:3128 --cacert /path/to/ca.pem https://example.com/
```

Check installed version inside the container:

```bash
docker exec tlsbridge cat /etc/tlsbridge/VERSION
# or
docker inspect -f '{{ index .Config.Labels "org.opencontainers.image.version" }}' tlsbridge
```

### 4. Client setup

See [README.md](./README.md#legacy-client-setup) — especially **Fedora 14** (no `update-ca-trust`).

### 5. When finished

Stop/disable the container in the Unraid Docker UI so it is not left running as an open LAN proxy.

---

## Option B — Community Apps (after publish)

1. Push image to GHCR as `ghcr.io/<user>/tlsbridge:0.1.0` and `:latest`.
2. Replace `YOUR_GITHUB_USERNAME` in `templates/tlsbridge.xml` and `ca_profile.xml`.
3. Submit the public GitHub repo at https://ca.unraid.net/submit/new
4. Users install from Community Apps → search “TLS Bridge”.

Details: [PACKAGING.md](./PACKAGING.md).

---

## Ports and security

| Port | Use | Public internet? |
|---|---|---|
| `3128` | HTTP proxy (CONNECT + ssl_bump) | **Never** |
| `8089` | Download `ca.pem` only | **Never** (LAN OK) |

Installing the Bridge CA only on legacy machines does not change trust on other devices.
