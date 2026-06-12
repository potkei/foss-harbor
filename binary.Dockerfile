# syntax=docker/dockerfile:1
# =============================================================================
# BINARY FALLBACK — LAST RESORT
# Downloads or installs a pre-built binary from the official upstream release.
# Use ONLY when source build is temporarily blocked (broken build chain, critical
# CVE deadline, upstream not publishing source archives, etc.).
#
# Method priority — pick the first one that applies:
#   A. go install    — Go project published to pkg.go.dev  ← PREFERRED for Go
#   B. cargo install — Rust project published to crates.io ← PREFERRED for Rust
#   C. pip / uv pip  — Python package published to PyPI    ← PREFERRED for Python
#   D. Binary archive download (tar.gz / zip)              ← fallback for all others
#
# Methods A–C use language-native package verification (module proxy / registry).
# Method D requires manual SHA256 + optional GPG verification.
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
ARG PROJECT_NAME=REPLACE_ME
ARG BUILD_DATE
ARG VCS_REF
ARG OUR_VERSION=${UPSTREAM_VERSION}-r1

# =============================================================================
# ── METHOD A: go install from Go module proxy ────────────────────────────────
# Use when upstream is a Go project published to pkg.go.dev.
# Go module proxy verifies checksums — no separate SHA256/GPG step needed.
# =============================================================================
FROM golang:1.26.4-bookworm AS downloader

ARG PROJECT_NAME
ARG UPSTREAM_VERSION

RUN --mount=type=cache,target=/go/pkg/mod \
    --mount=type=cache,target=/root/.cache/go-build \
    CGO_ENABLED=0 GOOS=linux GOARCH=amd64 \
    go install github.com/REPLACE_ORG/${PROJECT_NAME}@v${UPSTREAM_VERSION} && \
    cp /go/bin/${PROJECT_NAME} /usr/local/bin/${PROJECT_NAME}

# =============================================================================
# ── METHOD B: cargo install from crates.io ───────────────────────────────────
# Use when upstream is a Rust project published to crates.io.
# Replace the Method A FROM+RUN block above with this block.
# =============================================================================
# FROM rust:1.87.0-slim-bookworm AS downloader
#
# ARG PROJECT_NAME
# ARG UPSTREAM_VERSION
#
# RUN --mount=type=cache,target=/usr/local/cargo/registry \
#     --mount=type=cache,target=/root/.cache/cargo \
#     cargo install ${PROJECT_NAME} --version ${UPSTREAM_VERSION} \
#       --root /install

# =============================================================================
# ── METHOD C: pip / uv pip install from PyPI ─────────────────────────────────
# Use when upstream is a Python package published to PyPI.
# Replace the Method A FROM+RUN block above with this block.
# =============================================================================
# FROM python:3.13-slim-bookworm AS downloader
#
# ARG PROJECT_NAME
# ARG UPSTREAM_VERSION
#
# COPY --from=ghcr.io/astral-sh/uv:0.7.8 /uv /usr/local/bin/uv
#
# RUN --mount=type=cache,target=/root/.cache/uv \
#     uv pip install --system --no-cache-dir \
#       ${PROJECT_NAME}==${UPSTREAM_VERSION}

# =============================================================================
# ── METHOD D: Binary archive download (tar.gz / zip) ─────────────────────────
# Fallback when upstream does not publish to a language package registry.
# Replace the Method A FROM+RUN block above with this block.
# Requires: set BINARY_URL, BINARY_SHA256 (and optionally BINARY_GPG_URL) args.
# =============================================================================
# ARG BINARY_URL=REPLACE_ME
# ARG BINARY_SHA256=REPLACE_ME
# ARG BINARY_GPG_URL=
#
# FROM ubuntu:26.04 AS downloader
#
# ARG BINARY_URL
# ARG BINARY_SHA256
# ARG BINARY_GPG_URL
#
# # hadolint ignore=DL3008
# RUN --mount=type=cache,target=/var/cache/apt,sharing=locked \
#     --mount=type=cache,target=/var/lib/apt/lists,sharing=locked \
#     apt-get update && apt-get install -y --no-install-recommends \
#     curl gnupg ca-certificates
#
# WORKDIR /binary
#
# RUN curl -fsSL "${BINARY_URL}" -o binary.archive && \
#     echo "${BINARY_SHA256}  binary.archive" | sha256sum --check --strict && \
#     echo "SHA256 verified"
#
# # Verify GPG signature if provided
# RUN if [ -n "${BINARY_GPG_URL}" ]; then \
#       curl -fsSL "${BINARY_GPG_URL}" -o binary.archive.sig && \
#       gpg --verify binary.archive.sig binary.archive && \
#       echo "GPG signature verified"; \
#     fi
#
# # hadolint ignore=DL4006
# RUN if echo "${BINARY_URL}" | grep -qE '\.tar\.gz$|\.tgz$'; then \
#       tar -xzf binary.archive; \
#     elif echo "${BINARY_URL}" | grep -q '\.tar\.bz2$'; then \
#       tar -xjf binary.archive; \
#     elif echo "${BINARY_URL}" | grep -q '\.tar\.xz$'; then \
#       tar -xJf binary.archive; \
#     elif echo "${BINARY_URL}" | grep -q '\.zip$'; then \
#       apt-get update && apt-get install -y --no-install-recommends unzip && \
#       unzip binary.archive; \
#     fi

# =============================================================================
# Stage 2: Runtime Image
# =============================================================================
FROM ${BASE_IMAGE} AS runtime

ARG PROJECT_NAME
ARG UPSTREAM_VERSION
ARG OUR_VERSION
ARG BUILD_DATE
ARG VCS_REF

LABEL org.opencontainers.image.title="${PROJECT_NAME} (patched fork — BINARY FALLBACK)" \
      org.opencontainers.image.version="${OUR_VERSION}" \
      org.opencontainers.image.created="${BUILD_DATE}" \
      org.opencontainers.image.revision="${VCS_REF}" \
      org.opencontainers.image.source="https://github.com/REPLACE_ORG/REPLACE_REPO" \
      build.strategy="binary" \
      build.upstream.version="${UPSTREAM_VERSION}" \
      build.our.version="${OUR_VERSION}" \
      build.warning="BINARY FALLBACK ACTIVE — no CVE source patches applied"

# hadolint ignore=DL3008
RUN --mount=type=cache,target=/var/cache/apt,sharing=locked \
    --mount=type=cache,target=/var/lib/apt/lists,sharing=locked \
    apt-get update && apt-get install -y --no-install-recommends \
    ca-certificates && \
    rm -rf /var/lib/apt/lists/*

# Method A (go install): binary is at /usr/local/bin/${PROJECT_NAME}
# Method B (cargo install): binary is at /install/bin/${PROJECT_NAME}
# Method C (pip install): entry point is the installed script name
# Method D (archive): adjust path to match archive layout
COPY --from=downloader /usr/local/bin/${PROJECT_NAME} /usr/local/bin/${PROJECT_NAME}

RUN useradd --system --no-create-home --shell /usr/sbin/nologin appuser
USER appuser

EXPOSE 8080
ENTRYPOINT ["/usr/local/bin/REPLACE_ME"]
