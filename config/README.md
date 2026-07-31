# Config files for TLS Bridge

| File | Role |
|---|---|
| `squid.conf.template` | Squid template; entrypoint substitutes port, ACLs, cache |
| `openssl-inbound-legacy.cnf` | OpenSSL 3 defaults so inbound ssl_bump can use TLS 1.0 |

Runtime writes the live config to `/config/squid.conf` inside the container
(Unraid appdata). Set `PRESERVE_SQUID_CONF=true` to keep manual edits.
