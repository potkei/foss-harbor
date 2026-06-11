# syntax=docker/dockerfile:1
# =============================================================================
# harbor-portal — Source Build (Node.js / Angular)
# Harbor v2.15.1 web UI frontend
# Source: https://codeload.github.com/goharbor/harbor/legacy.tar.gz/refs/tags/v2.15.1
# =============================================================================

ARG BUILDER_IMAGE=node:22-bookworm-slim
ARG BASE_IMAGE=nginx:1.27-alpine
ARG UPSTREAM_VERSION=2.15.1
ARG UPSTREAM_ARCHIVE_URL=https://codeload.github.com/goharbor/harbor/legacy.tar.gz/refs/tags/v2.15.1
ARG UPSTREAM_SHA256=2e2276073da9745e8f82588a2b94be4990e64499a4418ae481a78c45585ac36b
ARG UPSTREAM_GPG_URL=
ARG PROJECT_NAME=harbor-portal
ARG BUILD_DATE
ARG VCS_REF
ARG OUR_VERSION=${UPSTREAM_VERSION}-r1

# =============================================================================
# Stage 1: Download & Verify
# =============================================================================
FROM ${BUILDER_IMAGE} AS downloader

ARG UPSTREAM_ARCHIVE_URL
ARG UPSTREAM_SHA256

RUN apt-get update && apt-get install -y --no-install-recommends \
    curl ca-certificates && \
    rm -rf /var/lib/apt/lists/*

WORKDIR /build

RUN curl -fsSL "${UPSTREAM_ARCHIVE_URL}" -o source.archive && \
    echo "${UPSTREAM_SHA256}  source.archive" | sha256sum --check --strict && \
    echo "SHA256 verified"

RUN tar -xzf source.archive && \
    mv $(ls -d */ | head -1) source/

# =============================================================================
# Stage 2: Apply CVE Patches
# =============================================================================
FROM downloader AS patcher

COPY patches/ /patches/

RUN if ls /patches/*.patch 1>/dev/null 2>&1; then \
      for p in $(ls /patches/*.patch | sort); do \
        echo "Applying: $(basename $p)..." && \
        patch -p1 -d /build/source/ < "$p" || \
        { echo "FAILED: $p" && exit 1; }; \
      done; \
    else \
      echo "No patches to apply"; \
    fi

# =============================================================================
# Stage 3: Build portal (Angular)
# =============================================================================
FROM patcher AS builder

WORKDIR /build/source/src/portal

RUN --mount=type=cache,target=/root/.npm \
    npm ci && npm run build -- --configuration production

# =============================================================================
# Stage 4: Runtime (nginx to serve static files)
# =============================================================================
FROM ${BASE_IMAGE} AS runtime

ARG UPSTREAM_VERSION
ARG OUR_VERSION
ARG BUILD_DATE
ARG VCS_REF

LABEL org.opencontainers.image.title="harbor-portal (patched fork)" \
      org.opencontainers.image.version="${OUR_VERSION}" \
      org.opencontainers.image.created="${BUILD_DATE}" \
      org.opencontainers.image.revision="${VCS_REF}" \
      org.opencontainers.image.source="https://github.com/potkei/foss-harbor" \
      build.strategy="source" \
      build.upstream.version="${UPSTREAM_VERSION}" \
      build.our.version="${OUR_VERSION}"

COPY --from=builder /build/source/src/portal/dist/harbor /usr/share/nginx/html

EXPOSE 80 443
CMD ["nginx", "-g", "daemon off;"]
