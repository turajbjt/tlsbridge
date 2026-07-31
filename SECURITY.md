# Security

TLS Bridge is an **intentional TLS MITM** (Squid `ssl_bump`) for legacy clients you control.

## What it does

1. Accepts HTTP `CONNECT` from allowed clients on the proxy port (default `3128`).
2. Terminates TLS toward the client (TLS 1.0+ allowed inbound).
3. Issues a dynamic certificate signed by the **Bridge CA**.
4. Opens a new TLS 1.2+ session to the origin and relays application data.

Anyone who can use the proxy and whose session is bumped can have that HTTPS traffic decrypted by the bridge operator (you).

## Hard requirements

- **LAN only.** Do not publish `3128` or `8089` to the internet or a WAN port-forward.
- **Allowlist.** Default `ALLOWED_CLIENTS` is RFC1918. Tighten further if you can.
- **CA trust only on legacy boxes.** Installing the Bridge CA makes that client trust you for HTTPS. Do not install it on daily-driver machines casually.
- **Stop when unused.** Disable/stop the container so it is not a standing open LAN proxy.

## What does *not* happen by default

- Publishing `ca.pem` on port `8089` does **not** redirect or intercept other devices.
- Devices that never set this proxy and never install the Bridge CA are unaffected.

## Sensitive data on disk

Appdata (e.g. `/mnt/user/appdata/tlsbridge`) contains:

- `ca/ca.key` — Bridge CA private key (protect this share)
- `ca/ca.pem` — Bridge CA certificate (distributed to clients)
- `certDB/` — dynamic leaf cert material
- `logs/` — access/cache logs (may include destinations)

Treat the Unraid host and appdata as sensitive.

## Legal / policy

Intercepting TLS may violate destination ToS or local policy. Use for your own systems and archives. This is not a VPN or anonymity tool.
