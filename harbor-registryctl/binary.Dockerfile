# syntax=docker/dockerfile:1
# =============================================================================
# BINARY FALLBACK — LAST RESORT
# Downloads or installs a pre-built binary from the official upstream release.
# Use ONLY when source build is temporarily blocked (broken build chain, critical
# CVE deadline, upstream not publishing source archives, etc.).
#
# Covered fallback methods (uncomment the section matching your case):
#   A. Download pre-built binary archive (zip / tar.gz) from upstream release page
#   B. go install — installs from Go module proxy
#   C. cargo install — installs from crates.io
#   D. pip / uv pip — installs Python package from PyPI
#
# LIMITATIONS:
#   - No CVE source patches can be applied
#   - Binary must be trusted as-is from upstream
#   - REQUIRES tech lead approval — document in CHANGELOG.md
#
# Container runtime compatibility:
#   Docker 23+ (BuildKit default)  — full cache mount support
#   Podman 4.2+ / Buildah 1.28+   — partial cache mount support
#   Podman <4.2                    — cache directives ignored, builds still work
# =============================================================================

# -----------------------------------------------------------------------------
# Build arguments — override via docker-compose or CLI
# -----------------------------------------------------------------------------
ARG BASE_IMAGE=ubuntu:26.04
ARG UPSTREAM_VERSION=REPLACE_ME
ARG BINARY_URL=REPLACE_ME
ARG BINARY_SHA256=REPLACE_ME
ARG BINARY_GPG_URL=
ARG PROJECT_NAME=harbor-registryctl
ARG BUILD_DATE
ARG VCS_REF
ARG OUR_VERSION=${UPSTREAM_VERSION}-r1

# =============================================================================
# ── METHOD A: Download pre-built binary archive from upstream release page ───
# Use when upstream publishes tar.gz / zip with pre-compiled binaries.
# =============================================================================
FROM ubuntu:26.04 AS downloader

ARG BINARY_URL
ARG BINARY_SHA256
ARG BINARY_GPG_URL

RUN --mount=type=cache,target=/var/cache/apt,sharing=locked     --mount=type=cache,target=/var/lib/apt/lists,sharing=locked     apt-get update && apt-get install -y --no-install-recommends     curl     gnupg     ca-certificates

WORKDIR /binary

# Download official binary release archive
RUN curl -fsSL "${BINARY_URL}" -o binary.archive &&     echo "Downloaded: ${BINARY_URL}"

# Verify SHA256 checksum — NEVER skip this even for binary downloads
RUN echo "${BINARY_SHA256}  binary.archive" | sha256sum --check --strict &&     echo "SHA256 checksum verified"

# Verify GPG signature if provided
RUN if [ -n "${BINARY_GPG_URL}" ]; then       curl -fsSL "${BINARY_GPG_URL}" -o binary.archive.sig &&       gpg --verify binary.archive.sig binary.archive &&       echo "GPG signature verified";     fi

# Extract binary
RUN if echo "${BINARY_URL}" | grep -qE '\.tar\.gz$|\.tgz$'; then       tar -xzf binary.archive;     elif echo "${BINARY_URL}" | grep -q '\.tar\.bz2$'; then       tar -xjf binary.archive;     elif echo "${BINARY_URL}" | grep -q '\.tar\.xz$'; then       tar -xJf binary.archive;     elif echo "${BINARY_URL}" | grep -q '\.zip$'; then       apt-get update && apt-get install -y --no-install-recommends unzip &&       unzip binary.archive;     fi

# =============================================================================
# Stage 2: Runtime Image
# =============================================================================
FROM ${BASE_IMAGE} AS runtime

ARG PROJECT_NAME
ARG UPSTREAM_VERSION
ARG OUR_VERSION
ARG BUILD_DATE
ARG VCS_REF

LABEL org.opencontainers.image.title="${PROJECT_NAME} (patched fork — BINARY FALLBACK)"       org.opencontainers.image.version="${OUR_VERSION}"       org.opencontainers.image.created="${BUILD_DATE}"       org.opencontainers.image.revision="${VCS_REF}"       org.opencontainers.image.source="https://github.com/potkei/foss-harbor"       build.strategy="binary"       build.upstream.version="${UPSTREAM_VERSION}"       build.our.version="${OUR_VERSION}"       build.warning="BINARY FALLBACK ACTIVE — no CVE source patches applied"

RUN --mount=type=cache,target=/var/cache/apt,sharing=locked     --mount=type=cache,target=/var/lib/apt/lists,sharing=locked     apt-get update && apt-get install -y --no-install-recommends     ca-certificates &&     rm -rf /var/lib/apt/lists/*

# TODO: Copy binary from the correct path inside the extracted archive (Method A)
#       or from the install path of go/cargo/pip install (Methods B-D).
COPY --from=downloader /binary/${PROJECT_NAME} /usr/local/bin/${PROJECT_NAME}

RUN useradd --system --no-create-home --shell /usr/sbin/nologin appuser
USER appuser

EXPOSE 8080
ENTRYPOINT ["/usr/local/bin/harbor-registryctl"]
