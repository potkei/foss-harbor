# syntax=docker/dockerfile:1
# =============================================================================
# harbor-db-migrator — Source Build
# Harbor v2.15.1 standalone database migrator (batch job)
# Source: https://codeload.github.com/goharbor/harbor/legacy.tar.gz/refs/tags/v2.15.1
#
# WARNING: Harbor 2.15.1 requires go 1.25.9 (go.mod minimum).
# Go 1.25.x has a known stdout CVE per team policy. Pinned to 1.25.9 as
# upstream minimum. Revisit when Harbor upgrades go.mod to 1.26+ and
# golang:1.26.x-bookworm is available.
# Attempted: 1.26.x (not yet available as Docker image at time of onboarding)
# =============================================================================

ARG BUILDER_IMAGE=golang:1.25.9-bookworm
ARG BASE_IMAGE=gcr.io/distroless/static-debian12
ARG UPSTREAM_VERSION=2.15.1
ARG UPSTREAM_ARCHIVE_URL=https://codeload.github.com/goharbor/harbor/legacy.tar.gz/refs/tags/v2.15.1
ARG UPSTREAM_SHA256=2e2276073da9745e8f82588a2b94be4990e64499a4418ae481a78c45585ac36b
ARG UPSTREAM_GPG_URL=
ARG PROJECT_NAME=harbor-db-migrator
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
RUN --mount=type=cache,target=/var/cache/apt,sharing=locked \
    --mount=type=cache,target=/var/lib/apt/lists,sharing=locked \
    apt-get update && apt-get install -y --no-install-recommends \
    curl ca-certificates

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
# Stage 3: Build harbor-db-migrator
# =============================================================================
FROM patcher AS builder


ARG PROJECT_NAME

WORKDIR /build/source/src

# hadolint ignore=DL4006
RUN --mount=type=cache,target=/go/pkg/mod \
    --mount=type=cache,target=/root/.cache/go-build \
    if find /patches/ -maxdepth 1 \( -name '*gomod*.patch' -o -name '*go-mod*.patch' \) | grep -q .; then \
      GONOSUMCHECK='*' GOFLAGS=-mod=mod go mod tidy; \
    else \
      go mod download; \
    fi && \
    CGO_ENABLED=0 GOOS=linux GOARCH=amd64 \
    go build \
      -trimpath \
      -ldflags="-s -w -extldflags '-static'" \
      -o /install/harbor-db-migrator \
      ./cmd/standalone-db-migrator/ && \
    file /install/harbor-db-migrator

# =============================================================================
# Stage 4: Runtime (distroless — no shell)
# Note: intended to run as a Kubernetes Job (pre-upgrade hook), not Deployment.
# =============================================================================
FROM ${BASE_IMAGE} AS runtime

ARG PROJECT_NAME
ARG UPSTREAM_VERSION
ARG OUR_VERSION
ARG BUILD_DATE
ARG VCS_REF

LABEL org.opencontainers.image.title="harbor-db-migrator (patched fork)" \
      org.opencontainers.image.version="${OUR_VERSION}" \
      org.opencontainers.image.created="${BUILD_DATE}" \
      org.opencontainers.image.revision="${VCS_REF}" \
      org.opencontainers.image.source="https://github.com/potkei/foss-harbor" \
      build.strategy="source" \
      build.upstream.version="${UPSTREAM_VERSION}" \
      build.our.version="${OUR_VERSION}"

COPY --from=builder /install/harbor-db-migrator /harbor-db-migrator

USER nonroot:nonroot

ENTRYPOINT ["/harbor-db-migrator"]
