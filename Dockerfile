# syntax=docker/dockerfile:1

ARG IAGON_NODE_VERSION=2.0.4
ARG IMAGE_VERSION=0.1.0

FROM ubuntu:24.04 AS installer
ARG IAGON_NODE_VERSION
ENV DEBIAN_FRONTEND=noninteractive

RUN apt-get update \
    && apt-get install -y --no-install-recommends ca-certificates curl sudo \
    && rm -rf /var/lib/apt/lists/*

RUN useradd -m -s /bin/bash iagoninstall \
    && echo 'iagoninstall ALL=(ALL) NOPASSWD:ALL' > /etc/sudoers.d/iagoninstall \
    && chmod 0440 /etc/sudoers.d/iagoninstall

USER iagoninstall
RUN curl -fsSL https://skywalker.luke.iagon.com/iagon-node/linux/install | sudo bash

USER root
RUN set -eux; \
    IAGON_NODE_BIN="$(find / -type f -name iagon-node -perm /111 2>/dev/null | head -n 1)"; \
    test -n "$IAGON_NODE_BIN"; \
    install -m 0755 "$IAGON_NODE_BIN" /usr/local/bin/iagon-node; \
    test "$(/usr/local/bin/iagon-node --version)" = "iagon-node ${IAGON_NODE_VERSION}"

FROM ubuntu:24.04
ARG IAGON_NODE_VERSION
ARG IMAGE_VERSION
ENV DEBIAN_FRONTEND=noninteractive \
    IAGON_MODE=start \
    IAGON_LOG_LEVEL=info \
    IAGON_CONFIG_DIR=/opt/iagon/iagon-node \
    IAGON_LEGACY_CONFIG_DIR=/root/iagon-node \
    IAGON_STORAGE_PATH=/mnt/iagon-storage \
    IAGON_AUTO_YES=0

LABEL org.opencontainers.image.title="Iagon Rust Node" \
      org.opencontainers.image.description="Containerized Iagon Rust storage node for Docker and TrueNAS" \
      org.opencontainers.image.version="${IMAGE_VERSION}" \
      org.opencontainers.image.iagon-node.version="${IAGON_NODE_VERSION}" \
      org.opencontainers.image.source="https://github.com/Cerkoryn/iagon-rust-node"

RUN apt-get update \
    && apt-get install -y --no-install-recommends ca-certificates bash tini \
    && rm -rf /var/lib/apt/lists/* \
    && mkdir -p /opt/iagon /root/iagon-node /mnt/iagon-storage /mnt/backup /run/openrc \
    && touch /run/openrc/softlevel

COPY --from=installer /usr/local/bin/iagon-node /usr/local/bin/iagon-node
COPY scripts/openrc-shims/rc-service /sbin/rc-service
COPY scripts/openrc-shims/rc-update /sbin/rc-update
COPY entrypoint.sh /usr/local/bin/iagon-entrypoint
RUN chmod +x /usr/local/bin/iagon-entrypoint /sbin/rc-service /sbin/rc-update \
    && test "$(iagon-node --version)" = "iagon-node ${IAGON_NODE_VERSION}"

VOLUME ["/opt/iagon", "/mnt/iagon-storage"]
EXPOSE 1024/tcp

ENTRYPOINT ["/usr/bin/tini", "--", "/usr/local/bin/iagon-entrypoint"]
CMD []
