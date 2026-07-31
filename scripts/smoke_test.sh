#!/usr/bin/env bash
# Smoke test for TLS Bridge (Docker). Run from repo root:
#   ./scripts/smoke_test.sh
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
IMAGE="${IMAGE:-tlsbridge:0.1.0}"
NAME="${NAME:-tlsbridge-smoke}"
PROXY_PORT="${PROXY_PORT:-13128}"
CA_PORT="${CA_PORT:-18089}"
WORKDIR="${ROOT}/.smoke-data"
CA_OUT="$(mktemp /tmp/tlsbridge-ca.XXXXXX.pem)"
BUILD_ARGS=(--build-arg "VERSION=0.1.0")

cleanup() {
  docker rm -f "${NAME}" >/dev/null 2>&1 || true
  # Use alpine + explicit entrypoint so we never re-run Squid during cleanup.
  docker run --rm --entrypoint sh \
    -v "${WORKDIR}:/config" alpine:3.20 \
    -c 'rm -rf /config/*' >/dev/null 2>&1 || true
  rm -rf "${WORKDIR}" 2>/dev/null || true
  rm -f "${CA_OUT}" 2>/dev/null || true
}
trap cleanup EXIT

docker rm -f "${NAME}" >/dev/null 2>&1 || true
mkdir -p "${WORKDIR}"
docker run --rm --entrypoint sh \
  -v "${WORKDIR}:/config" alpine:3.20 \
  -c 'rm -rf /config/*' >/dev/null 2>&1 || true

echo "==> Building ${IMAGE}"
docker build "${BUILD_ARGS[@]}" -t "${IMAGE}" -t tlsbridge:local "${ROOT}"

echo "==> Starting container"
docker run -d --name "${NAME}" \
  -p "${PROXY_PORT}:3128" \
  -p "${CA_PORT}:8089" \
  -v "${WORKDIR}:/config" \
  -e ALLOWED_CLIENTS="10.0.0.0/8,172.16.0.0/12,192.168.0.0/16" \
  "${IMAGE}" >/dev/null

echo "==> Waiting for Squid"
ready=0
for i in $(seq 1 45); do
  if docker exec "${NAME}" squidclient -h 127.0.0.1 -p 3128 mgr:info >/dev/null 2>&1; then
    ready=1
    break
  fi
  # Fail fast if container exited
  if ! docker ps --format '{{.Names}}' | grep -qx "${NAME}"; then
    echo "Container exited early:" >&2
    docker logs "${NAME}" >&2 || true
    exit 1
  fi
  sleep 1
done
if [ "${ready}" -ne 1 ]; then
  echo "Squid did not become ready" >&2
  docker logs "${NAME}" >&2 || true
  exit 1
fi

echo "==> CA download on :${CA_PORT}"
curl -fsS "http://127.0.0.1:${CA_PORT}/ca.pem" -o "${CA_OUT}"
grep -q "BEGIN CERTIFICATE" "${CA_OUT}"

echo "==> HTTPS via proxy (modern curl → bump → origin TLS 1.2+)"
curl -fsS -o /dev/null -w "HTTP %{http_code}\n" \
  --proxy "http://127.0.0.1:${PROXY_PORT}" \
  --cacert "${CA_OUT}" \
  --max-time 30 \
  "https://example.com/"

echo "==> Recent access log"
docker exec "${NAME}" sh -c 'tail -n 8 /config/logs/access.log' || true

echo "==> TLS floor config checks"
docker exec "${NAME}" sh -c 'grep -E "MinProtocol|CipherString" /etc/tlsbridge/openssl-inbound-legacy.cnf'
docker exec "${NAME}" sh -c 'grep -A8 "^http_port" /config/squid.conf'
docker exec -u root "${NAME}" sh -c 'tr "\0" "\n" < /proc/1/environ | grep OPENSSL_CONF || true'

echo "==> Smoke test passed"
