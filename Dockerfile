# syntax=docker/dockerfile:1
# Multi-stage container build for blood-lg (single native Blood binary + OpenSSH client)

FROM debian:bookworm-slim AS builder

ARG BLOOD_VERSION=0.0.30
ARG TARGETARCH=amd64

RUN apt-get update \
    && apt-get install -y --no-install-recommends \
       ca-certificates clang-19 curl git libc6-dev lld-19 \
    && rm -rf /var/lib/apt/lists/*

RUN set -eu; \
    case "${TARGETARCH}" in \
      amd64) host="linux-x86_64" ;; \
      arm64) host="linux-arm64" ;; \
      *) echo "Unsupported TARGETARCH: ${TARGETARCH}" >&2; exit 1 ;; \
    esac; \
    archive="blood-${BLOOD_VERSION}-${host}.tar.gz"; \
    base="https://github.com/anomalyco/blood/releases/download/v${BLOOD_VERSION}"; \
    tmp="$(mktemp -d)"; \
    curl -fsSL "${base}/${archive}" -o "${tmp}/${archive}"; \
    curl -fsSL "${base}/SHA256SUMS.txt" -o "${tmp}/SHA256SUMS.txt"; \
    (cd "${tmp}" && grep "  ${archive}\$" SHA256SUMS.txt > archive.sha256 && sha256sum -c archive.sha256); \
    mkdir -p /opt/blood; \
    tar -xzf "${tmp}/${archive}" -C /opt/blood; \
    rm -rf "${tmp}"

ENV PATH="/opt/blood:${PATH}"
ENV BLOOD_CC="clang-19"
WORKDIR /src
COPY . .

RUN mkdir -p /out \
    && blood pkg fetch \
    && blood check --frozen \
    && blood build --release --frozen blood_lg.main -o /out/blood-lg \
    && /out/blood-lg --version

FROM debian:bookworm-slim AS runtime

RUN apt-get update \
    && apt-get install -y --no-install-recommends \
       ca-certificates curl openssh-client \
    && rm -rf /var/lib/apt/lists/* \
    && groupadd --gid 10001 blood-lg \
    && useradd --uid 10001 --gid 10001 --home-dir /var/lib/blood-lg --create-home --shell /usr/sbin/nologin blood-lg \
    && mkdir -p /etc/blood-lg \
    && chown -R blood-lg:blood-lg /var/lib/blood-lg /etc/blood-lg

COPY --from=builder /out/blood-lg /usr/local/bin/blood-lg
COPY examples/blood-lg.toml /etc/blood-lg/blood-lg.toml

USER 10001:10001
WORKDIR /var/lib/blood-lg
EXPOSE 8080 11019

HEALTHCHECK --interval=30s --timeout=5s --start-period=5s --retries=3 \
  CMD ["curl", "-fsS", "http://127.0.0.1:8080/api/v1/health"]

ENTRYPOINT ["/usr/local/bin/blood-lg"]
CMD ["serve", "--config", "/etc/blood-lg/blood-lg.toml", "--bind", "0.0.0.0:8080"]
