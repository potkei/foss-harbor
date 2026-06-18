# Changelog

## [2.14.4-r2] - 2026-06-18

### Security
- Fix CVE-2026-33540 (HIGH) — `github.com/distribution/distribution` bumped v2.8.2 → v2.8.3
  (via go.mod replace directive: `github.com/docker/distribution => github.com/distribution/distribution`)
  Affected: harbor-core, harbor-jobservice, harbor-registryctl, harbor-exporter
  Patch: `{component}/patches/0002-CVE-2026-33540-gomod-bump-distribution.patch`

### [BLOCKED] CVE-2026-32286 — no fix available
- Package: `github.com/jackc/pgproto3/v2 v2.3.3` (indirect via `pgx/v4 v4.18.3`)
- pgx v4 is EOL; pgproto3/v2 is frozen at v2.3.3 (final release, no v2.3.4+)
- Fix requires Harbor upstream to migrate pgx v4 → v5 (pgproto3 is bundled in pgx/v5)
- Scan exception added: `.cicd/scan-exceptions.yml` — expiry 2026-12-18
- Review: 2026-09-18 or when Harbor releases pgx v5 migration

---

## [2.14.4-r1] - 2026-06-18

### Initial
- Forked from upstream Harbor 2.14.4 (downgrade branch — client pinned to 2.14.4)
- Source: https://codeload.github.com/goharbor/harbor/legacy.tar.gz/refs/tags/v2.14.4
- SHA256: 51339ad73b43b3a8ee6e7f760a962963e9532c63b6a1c55edeb3e51fca74896b (computed locally)
- License: Apache-2.0
- Build mode: DAG / multi-component (source build)
- Components: harbor-core, harbor-jobservice, harbor-registryctl, harbor-exporter, harbor-db-migrator, harbor-portal
- Builder upgraded to golang:1.26.4-bookworm to resolve 8 HIGH stdlib CVEs
  (Harbor 2.14.4 go.mod minimum is go 1.25.9; 1.26.4 confirmed compatible)

### Known CVEs (see hotfix/2.14.4-CVE-2026-32286-CVE-2026-33540)
| CVE | Package | Affected components | Status |
|-----|---------|---------------------|--------|
| CVE-2026-32286 | github.com/jackc/pgproto3/v2 v2.3.3 | all 5 Go components | BLOCKED — pgx v4 EOL, no v2.3.4 exists; scan exception added |
| CVE-2026-33540 | github.com/distribution/distribution v2.8.2+incompatible | core, exporter, jobservice, registryctl | Fixed → v2.8.3 in r2 |

---

## [2.15.1-r1] - 2026-06-11

### Initial
- Forked from upstream Harbor 2.15.1
- Source: https://codeload.github.com/goharbor/harbor/legacy.tar.gz/refs/tags/v2.15.1
- SHA256: 2e2276073da9745e8f82588a2b94be4990e64499a4418ae481a78c45585ac36b (computed locally)
- License: Apache-2.0
- Build mode: DAG / multi-component (source build)
- Components: harbor-core, harbor-jobservice, harbor-registryctl, harbor-exporter, harbor-db-migrator, harbor-portal
- Registry: localhost:5000 (Zot)
- WARNING: Harbor 2.15.1 requires go 1.25.9. Go 1.25.x has a known stdout CVE per team policy.
  Revisit when Harbor upgrades go.mod minimum and golang:1.26.x-bookworm is available.
