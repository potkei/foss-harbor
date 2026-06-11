# Claude Code — foss-harbor (Harbor 2.15.1)

> **Read `.agents/CONSTITUTION.md` first.** This file is the Claude Code adapter only.
> Full rules, folder map, team SLAs, patch format, and roadmap live in CONSTITUTION.md.

---

## Harbor-Specific Notes

This repo is a managed fork of **Harbor 2.15.1** (multi-component OCI registry platform).

**Build mode: DAG** — all components build independently in parallel (batch 1 only, no inter-component deps).

**Components (6 total):**
| Component | Folder | Language | Port |
|---|---|---|---|
| harbor-core | `harbor-core/` | Go | 8080 |
| harbor-jobservice | `harbor-jobservice/` | Go | 8080 |
| harbor-registryctl | `harbor-registryctl/` | Go | 8080 |
| harbor-exporter | `harbor-exporter/` | Go | 9090 |
| harbor-db-migrator | `harbor-db-migrator/` | Go | — (batch job) |
| harbor-portal | `harbor-portal/` | Node.js/Angular | 80/443 |

**Go version conflict (active):** Harbor 2.15.1 `go.mod` requires `go 1.25.9` minimum.
Go 1.25.x is PROHIBITED by team CVE policy (stdout CVE). All Go component Dockerfiles
are pinned to `golang:1.25.9-bookworm` with a prominent WARNING comment.
Revisit when Harbor upgrades `go.mod` to 1.26+ and `golang:1.26.x-bookworm` is available.

**DAG config:** `build.dag.yml` at repo root.

---

## Critical Rules (quick ref — details in CONSTITUTION.md)

- **Source build always first**: `source.Dockerfile` (or `{component}/source.Dockerfile` in DAG mode) — never default to binary
- **Runtime image priority**: `scratch` → `distroless` → `*-slim` — never full OS images
- **Version format**: `{upstream}-r{N}` — e.g. `6.0.0-r1` → `6.0.0-r2` → `6.1.0-r1`
- **Hotfix branches**: `hotfix/{upstream_version}-{CVE-ID}` — e.g. `hotfix/6.0.0-CVE-2024-1234`
- **Script files**: `.sh.txt` extension only — enterprise policy blocks `.sh`
- **No `latest` tags** in any Dockerfile — pin to explicit version (`ubuntu:26.04`, `eclipse-temurin:25-jdk-noble`)
- **No push / merge** without explicit human confirmation

---

## Folder Separation (strict)

| Path | Purpose |
|---|---|
| `.cicd/` | CI/CD pipeline only — Jenkins, scan configs, `.env`, secrets |
| `.local/` | Local dev only — compose files, tool Dockerfiles |
| `source.Dockerfile`, `binary.Dockerfile` | Always at repo root — scaffolding templates, never moved |
| `{project}-{component}/` | Per-component root-level folder in DAG mode — e.g. `harbor-core/`, `harbor-portal/` |
| `{project}-{component}/source.Dockerfile` | Component source build — inside its component folder |
| `build.dag.yml` | Component chain definition — at repo root when DAG mode is active |
| `mkdocs.yml` | Always at repo root — MkDocs auto-discovers it |

`.cicd/scan-versions.env` is shared between local and CI — do not duplicate it.

---

## AI Behavior Directives

| Trigger | Action |
|---|---|
| Asked to build | Default to source build (`source.Dockerfile`; DAG mode: `{component}/source.Dockerfile`) |
| Asked to run locally | Use `.local/docker-compose.run.yml` |
| Asked to patch a CVE | Branch `hotfix/{version}-{CVE-ID}`, follow `.agents/skills/cve-patch.md` |
| Asked to onboard a new FOSS project | Follow `.agents/skills/onboard-foss-project.md` |
| Asked to switch build strategy | Follow `.agents/skills/build-strategy-switch.md` |
| Asked to release | Follow `.agents/skills/release.md` |
| Asked to sync upstream | Follow `.agents/skills/upstream-sync.md` |
| Asked to contribute patch upstream | Follow `.agents/skills/upstream-contribute.md` |
| Asked to run security scan | Follow `.agents/skills/security-scan.md` |
| Go project CVE in dependency | Follow `.agents/skills/go-dependency-patch.md` |
| Asked to add a DAG component | Follow `.agents/skills/dag-add-component.md` |
| Editing a Dockerfile | Preserve both root templates (`source.Dockerfile`, `binary.Dockerfile`) |
| Project has `build.dag.yml` | DAG mode — per-component folders at root (`harbor-core/`, `harbor-portal/` etc.); use `dag-add-component` skill |
| Noticing a `latest` tag | Flag it and suggest current stable pinned version (verify on Docker Hub first) |
| Finding secrets in code | Refuse to commit; alert user immediately |
| Editing `.local/` tool Dockerfiles | Keep `python:*-slim` + `uv` pattern — never fat images |
| Adding a new `.local/` compose service | Add `pull_policy: missing`; add `image:` if `build:` is used |

---

## Programming Language Version Policy

- `latest` **tag** is prohibited — always pin to an explicit version number (`ubuntu:26.04`, not `ubuntu:latest`)
- **Always attempt the latest stable first** — never pre-emptively use an older version
- **Progressive probe on failure**: latest → latest-1 minor → latest-2 minor → … until build passes
  - Floor: never go below the version the upstream FOSS project itself requires
  - If all versions fail: report every attempt + error, then ask user which version to risk
- **Document the probe result** in Dockerfile comment + CHANGELOG: versions tried, errors, chosen version, revisit note
- Never silently pin an old version — always show what was attempted and why it was chosen
- Details and full algorithm: CONSTITUTION.md §Progressive Version Probe

---

## Prohibited

- No unrequested features, refactoring, or "improvements"
- No merge or push without explicit human confirmation
- No bypassing checksum verification or scan gates
- No `latest` tags in any Dockerfile
- No `.sh` / `.py` / `.bat` script files committed (use `.txt`)
- No compose files or tool Dockerfiles placed in `.cicd/`
- No moving `*.Dockerfile` files out of repo root
- No moving `mkdocs.yml` out of repo root
- No touching `.cicd/docker-resources/secrets/`

---

*Constitution version: 1.6.0 | Last updated: 2026-06-11*
