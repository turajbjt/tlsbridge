# syntax=docker/dockerfile:1
# TLS Bridge — Squid ssl_bump forward proxy for legacy TLS 1.0 clients.

FROM debian:bookworm-slim

ARG DEBIAN_FRONTEND=noninteractive
ARG VERSION=0.1.0

LABEL org.opencontainers.image.title="TLS Bridge" \
      org.opencontainers.image.description="Forward HTTPS proxy (Squid ssl_bump) for legacy TLS 1.0 clients on Unraid" \
      org.opencontainers.image.version="${VERSION}" \
      org.opencontainers.image.licenses="GPL-3.0-or-later" \
      org.opencontainers.image.source="https://github.com/YOUR_GITHUB_USERNAME/unraid_tlsbridge"

RUN apt-get update \
    && apt-get install -y --no-install-recommends \
        squid-openssl \
        squidclient \
        openssl \
        ca-certificates \
        curl \
        python3 \
    && rm -rf /var/lib/apt/lists/* \
    && mkdir -p /config/ca /config/certDB /config/logs /config/cache /etc/tlsbridge \
    && chown -R proxy:proxy /config

COPY VERSION /etc/tlsbridge/VERSION
COPY config/squid.conf.template /etc/tlsbridge/squid.conf.template
COPY config/openssl-inbound-legacy.cnf /etc/tlsbridge/openssl-inbound-legacy.cnf
COPY scripts/entrypoint.sh /entrypoint.sh
COPY scripts/ca_http_server.py /usr/local/bin/ca_http_server.py

RUN chmod +x /entrypoint.sh /usr/local/bin/ca_http_server.py

ENV TLSBRIDGE_VERSION=${VERSION} \
    PROXY_PORT=3128 \
    CA_HTTP_PORT=8089 \
    ENABLE_CA_HTTP=true \
    ALLOWED_CLIENTS=10.0.0.0/8,172.16.0.0/12,192.168.0.0/16 \
    ENABLE_SSL_BUMP=true \
    CACHE_SIZE_MB=0 \
    CA_CN="Unraid TLS Bridge CA" \
    CA_ORG="TLSBridge" \
    CA_COUNTRY=US \
    REGENERATE_CA=false \
    PRESERVE_SQUID_CONF=false \
    TZ=UTC

VOLUME ["/config"]
EXPOSE 3128 8089

HEALTHCHECK --interval=30s --timeout=5s --start-period=25s --retries=3 \
    CMD squidclient -h 127.0.0.1 -p "${PROXY_PORT}" mgr:info >/dev/null 2>&1 || exit 1

ENTRYPOINT ["/entrypoint.sh"]
