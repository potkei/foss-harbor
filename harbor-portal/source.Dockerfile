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

# hadolint ignore=DL3008
# python3 and build-essential are required for @parcel/watcher native module
RUN --mount=type=cache,target=/var/cache/apt,sharing=locked \
    --mount=type=cache,target=/var/lib/apt/lists,sharing=locked \
    apt-get update && apt-get install -y --no-install-recommends \
    curl ca-certificates python3 build-essential

WORKDIR /build

# hadolint ignore=DL4006
RUN curl -fsSL "${UPSTREAM_ARCHIVE_URL}" -o source.archive && \
    echo "${UPSTREAM_SHA256}  source.archive" | sha256sum --check --strict && \
    echo "SHA256 verified"

# hadolint ignore=DL4006
RUN tar -xzf source.archive && \
    extracted=$(find . -maxdepth 1 -mindepth 1 -type d | head -1) && \
    mv -- "$extracted" source/

# =============================================================================
# Stage 2: Apply CVE Patches
# =============================================================================
FROM downloader AS patcher


COPY patches/ /patches/

# hadolint ignore=DL4006
RUN find /patches/ -maxdepth 1 -name '*.patch' | sort > /tmp/.patch_list \
    && if [ -s /tmp/.patch_list ]; then \
         while IFS= read -r p; do \
           echo "Applying: $(basename "$p")..." ; \
           if ! patch -p1 -d /build/source/ < "$p"; then \
             echo "FAILED: $p"; exit 1; \
           fi ; \
         done < /tmp/.patch_list ; \
       else \
         echo "No patches to apply" ; \
       fi \
    && rm -f /tmp/.patch_list

# =============================================================================
# Stage 3: Build portal (Angular)
# =============================================================================
FROM patcher AS builder


WORKDIR /build/source/src/portal

# hadolint ignore=DL3016,DL4006
# NOTE: Harbor 2.15.1 release archive has a stale package-lock.json
# (missing cytoscape@3.34.0 and d3-selection@3.0.0), so npm ci fails.
# npm install resolves from package.json; archive is SHA256-verified.
# NODE_OPTIONS: Angular 16 production AOT build is RAM-intensive; 4GB avoids OOM.
RUN --mount=type=cache,target=/root/.npm \
    npm install --no-fund --no-audit && \
    NODE_OPTIONS="--max_old_space_size=4096" npm run build -- --configuration production

# =============================================================================
# Stage 4: Runtime (nginx to serve static files)
# =============================================================================
FROM ${BASE_IMAGE} AS runtime

# Upgrade all Alpine packages to fix CVEs in libcrypto3, libssl3, libexpat,
# libpng, libxml2, musl, nghttp2-libs, zlib found in nginx:1.27-alpine base.
# hadolint ignore=DL3018
RUN apk upgrade --no-cache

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

COPY --from=builder /build/source/src/portal/dist /usr/share/nginx/html

EXPOSE 80 443
CMD ["nginx", "-g", "daemon off;"]
