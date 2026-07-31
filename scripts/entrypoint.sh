#!/bin/sh
# TLS Bridge entrypoint: Bridge CA + Squid ssl_bump + optional CA HTTP download.
set -eu

CONFIG_ROOT="${CONFIG_ROOT:-/config}"
CA_DIR="${CONFIG_ROOT}/ca"
CERT_DB="${CONFIG_ROOT}/certDB"
LOG_DIR="${CONFIG_ROOT}/logs"
CACHE_DIR="${CONFIG_ROOT}/cache"
SQUID_CONF="${CONFIG_ROOT}/squid.conf"
TEMPLATE_CONF="${TEMPLATE_CONF:-/etc/tlsbridge/squid.conf.template}"
OPENSSL_LEGACY_CONF="${OPENSSL_LEGACY_CONF:-/etc/tlsbridge/openssl-inbound-legacy.cnf}"

PROXY_PORT="${PROXY_PORT:-3128}"
CA_HTTP_PORT="${CA_HTTP_PORT:-8089}"
ENABLE_CA_HTTP="${ENABLE_CA_HTTP:-true}"
ALLOWED_CLIENTS="${ALLOWED_CLIENTS:-10.0.0.0/8,172.16.0.0/12,192.168.0.0/16}"
CA_CN="${CA_CN:-Unraid TLS Bridge CA}"
CA_ORG="${CA_ORG:-TLSBridge}"
CA_COUNTRY="${CA_COUNTRY:-US}"
REGENERATE_CA="${REGENERATE_CA:-false}"
CACHE_SIZE_MB="${CACHE_SIZE_MB:-0}"
PRESERVE_SQUID_CONF="${PRESERVE_SQUID_CONF:-false}"

CA_HTTP_PID=""
SQUID_PID=""

TLSBRIDGE_VERSION="${TLSBRIDGE_VERSION:-unknown}"
if [ -f /etc/tlsbridge/VERSION ]; then
    TLSBRIDGE_VERSION="$(tr -d '[:space:]' < /etc/tlsbridge/VERSION)"
fi

mkdir -p "${CA_DIR}" "${LOG_DIR}" "${CACHE_DIR}"

# Persist version next to appdata so operators can see what was last started.
printf '%s\n' "${TLSBRIDGE_VERSION}" > "${CONFIG_ROOT}/VERSION"

log() {
    echo "tlsbridge: $*"
}

die() {
    echo "tlsbridge ERROR: $*" >&2
    exit 1
}

cleanup() {
    if [ -n "${SQUID_PID}" ] && kill -0 "${SQUID_PID}" 2>/dev/null; then
        log "Stopping Squid (pid ${SQUID_PID})..."
        squid -f "${SQUID_CONF}" -k shutdown 2>/dev/null || kill "${SQUID_PID}" 2>/dev/null || true
        wait "${SQUID_PID}" 2>/dev/null || true
        SQUID_PID=""
    fi
    if [ -n "${CA_HTTP_PID}" ] && kill -0 "${CA_HTTP_PID}" 2>/dev/null; then
        log "Stopping CA HTTP (pid ${CA_HTTP_PID})..."
        kill "${CA_HTTP_PID}" 2>/dev/null || true
        wait "${CA_HTTP_PID}" 2>/dev/null || true
        CA_HTTP_PID=""
    fi
}

on_signal() {
    log "Signal received — shutting down"
    cleanup
    exit 0
}

trap on_signal TERM INT

log "TLS Bridge v${TLSBRIDGE_VERSION} starting"

generate_ca() {
    log "Generating Bridge CA under ${CA_DIR} ..."
    openssl req -new -newkey rsa:4096 -sha256 -days 3650 -nodes -x509 \
        -subj "/C=${CA_COUNTRY}/O=${CA_ORG}/CN=${CA_CN}" \
        -keyout "${CA_DIR}/ca.key" \
        -out "${CA_DIR}/ca.pem"
    chmod 600 "${CA_DIR}/ca.key"
    chmod 644 "${CA_DIR}/ca.pem"
    cp "${CA_DIR}/ca.pem" "${CA_DIR}/tlsbridge-ca.pem"
}

write_localnet_acls_file() {
    dest=$1
    : > "${dest}"
    old_ifs=$IFS
    IFS=,
    # shellcheck disable=SC2086
    set -- ${ALLOWED_CLIENTS}
    IFS=$old_ifs
    count=0
    for cidr in "$@"; do
        cidr=$(printf '%s' "${cidr}" | tr -d '[:space:]')
        [ -n "${cidr}" ] || continue
        printf 'acl localnet src %s\n' "${cidr}" >> "${dest}"
        count=$((count + 1))
    done
    [ "${count}" -gt 0 ] || die "ALLOWED_CLIENTS produced no ACLs"
}

write_cache_directives_file() {
    dest=$1
    if [ "${CACHE_SIZE_MB}" = "0" ] || [ -z "${CACHE_SIZE_MB}" ]; then
        printf 'cache deny all\n' > "${dest}"
    else
        {
            printf 'cache_dir ufs /config/cache %s 16 256\n' "${CACHE_SIZE_MB}"
            printf 'maximum_object_size 512 MB\n'
        } > "${dest}"
    fi
}

write_squid_conf() {
    [ -f "${TEMPLATE_CONF}" ] || die "Missing template ${TEMPLATE_CONF}"

    acls_file=$(mktemp)
    cache_file=$(mktemp)
    write_localnet_acls_file "${acls_file}"
    write_cache_directives_file "${cache_file}"

    # Substitute placeholders line-by-line (portable; avoids awk multiline -v issues).
    : > "${SQUID_CONF}.tmp"
    while IFS= read -r line || [ -n "${line}" ]; do
        case "${line}" in
            *__PROXY_PORT__*)
                printf '%s\n' "${line}" | sed "s/__PROXY_PORT__/${PROXY_PORT}/g" >> "${SQUID_CONF}.tmp"
                ;;
            *__LOCALNET_ACLS__*)
                cat "${acls_file}" >> "${SQUID_CONF}.tmp"
                ;;
            *__CACHE_DIRECTIVES__*)
                cat "${cache_file}" >> "${SQUID_CONF}.tmp"
                ;;
            *)
                printf '%s\n' "${line}" >> "${SQUID_CONF}.tmp"
                ;;
        esac
    done < "${TEMPLATE_CONF}"

    rm -f "${acls_file}" "${cache_file}"
    mv "${SQUID_CONF}.tmp" "${SQUID_CONF}"
    log "Wrote ${SQUID_CONF} (port=${PROXY_PORT}, cache_mb=${CACHE_SIZE_MB})"
}

if [ "${REGENERATE_CA}" = "true" ]; then
    log "REGENERATE_CA=true — removing existing Bridge CA and cert DB"
    rm -f "${CA_DIR}/ca.pem" "${CA_DIR}/ca.key" "${CA_DIR}/tlsbridge-ca.pem"
    rm -rf "${CERT_DB}"
fi

if [ ! -f "${CA_DIR}/ca.pem" ] || [ ! -f "${CA_DIR}/ca.key" ]; then
    generate_ca
else
    log "Using existing Bridge CA at ${CA_DIR}/ca.pem"
    cp "${CA_DIR}/ca.pem" "${CA_DIR}/tlsbridge-ca.pem"
fi

# security_file_certgen -c must create the directory itself (fails if it already exists).
if [ ! -f "${CERT_DB}/index.txt" ]; then
    if [ -x /usr/lib/squid/security_file_certgen ]; then
        log "Initializing certificate DB at ${CERT_DB}"
        rm -rf "${CERT_DB}"
        /usr/lib/squid/security_file_certgen -c -s "${CERT_DB}" -M 20MB
    else
        die "security_file_certgen not found — squid-openssl package required"
    fi
fi

if [ "${PRESERVE_SQUID_CONF}" = "true" ] && [ -f "${SQUID_CONF}" ]; then
    log "PRESERVE_SQUID_CONF=true — keeping existing ${SQUID_CONF}"
else
    write_squid_conf
fi

export OPENSSL_CONF="${OPENSSL_LEGACY_CONF}"
squid -f "${SQUID_CONF}" -k parse || die "squid.conf failed validation"

chown -R proxy:proxy "${CONFIG_ROOT}" 2>/dev/null || true

if [ "${ENABLE_CA_HTTP}" = "true" ]; then
    CA_PATH="${CA_DIR}/ca.pem" CA_HTTP_PORT="${CA_HTTP_PORT}" \
        python3 /usr/local/bin/ca_http_server.py &
    CA_HTTP_PID=$!
    log "CA download HTTP listening on :${CA_HTTP_PORT} (pid ${CA_HTTP_PID})"
fi

log "Starting Squid on :${PROXY_PORT} (ssl_bump, inbound TLS≥1.0, outbound TLS≥1.2)"
# Run Squid as a child so we can forward signals and stop the CA HTTP helper.
squid -f "${SQUID_CONF}" -NYCd 1 &
SQUID_PID=$!
set +e
wait "${SQUID_PID}"
exit_code=$?
set -e
SQUID_PID=""
cleanup
exit "${exit_code}"
