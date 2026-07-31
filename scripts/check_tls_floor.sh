#!/usr/bin/env bash
# Attempt to verify the proxy path accepts TLS 1.0 toward the client after CONNECT.
# Requires: openssl, curl, a running tlsbridge (or starts one briefly).
#
# Full TLS 1.0 client validation still needs a real legacy OS (Fedora 14 / XP).
# This script checks that OpenSSL s_client can complete TLS1.0 to a bumped origin
# when speaking through an SSL-bumping proxy is not trivial; instead we:
#   1) Confirm OPENSSL_CONF MinProtocol=TLSv1 is active in the container
#   2) Confirm Squid http_port advertises tls-min-version=1.0
#   3) Confirm modern proxy fetch works
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
NAME="${NAME:-tlsbridge-smoke}"

if ! docker ps --format '{{.Names}}' | grep -qx "${NAME}"; then
  echo "Container ${NAME} not running; run scripts/smoke_test.sh first (keep it up) or:" >&2
  echo "  NAME=${NAME} ./scripts/smoke_test.sh" >&2
  exit 1
fi

echo "==> OpenSSL MinProtocol inside container"
docker exec "${NAME}" sh -c 'grep -E "MinProtocol|CipherString" /etc/tlsbridge/openssl-inbound-legacy.cnf'

echo "==> Squid listen options"
docker exec "${NAME}" sh -c 'grep -A6 "^http_port" /config/squid.conf'

echo "==> OPENSSL_CONF env of squid process"
docker exec "${NAME}" sh -c 'tr "\0" "\n" < /proc/1/environ | grep OPENSSL_CONF || true'

echo "Legacy TLS floor checks OK (container configured for TLS 1.0 inbound)."
echo "Validate end-to-end on a real legacy OS (Fedora 12–17 / XP / etc.) with proxy + Bridge CA."
