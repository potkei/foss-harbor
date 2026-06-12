# Changelog

## [2.15.1-r1] - 2026-06-12

### Security — CVE scan and remediation (Trivy, 2026-06-12)

**Fixed (8 HIGH CVEs — Go stdlib upgrade):**
All 5 Go components (core, jobservice, registryctl, exporter, db-migrator) rebuilt with
`golang:1.26.4-bookworm` (was `golang:1.25.9-bookworm`). golang:1.26.4 was confirmed available
on 2026-06-12. Harbor 2.15.1 compiles cleanly with Go 1.26.x.

| CVE | Package | Fixed in |
|-----|---------|----------|
| CVE-2026-33811 | stdlib v1.25.9 | go 1.26.3 |
| CVE-2026-33814 | stdlib v1.25.9 | go 1.26.3 |
| CVE-2026-39820 | stdlib v1.25.9 | go 1.26.3 |
| CVE-2026-39823 | stdlib v1.25.9 | go 1.26.3 |
| CVE-2026-39825 | stdlib v1.25.9 | go 1.26.3 |
| CVE-2026-39836 | stdlib v1.25.9 | go 1.26.3 |
| CVE-2026-42499 | stdlib v1.25.9 | go 1.26.3 |
| CVE-2026-42504 | stdlib v1.25.9 | go 1.26.4 |

**No fix available (3 HIGH CVEs — accepted risk, upstream has no patch):**

| CVE | Package | Affected components | Status |
|-----|---------|---------------------|--------|
| CVE-2026-33540 | github.com/distribution/distribution v2.8.2+incompatible | core, exporter, jobservice, registryctl | No upstream fix |
| CVE-2026-35172 | github.com/distribution/distribution v2.8.2+incompatible | core, exporter, jobservice, registryctl | No upstream fix |
| CVE-2026-32286 | github.com/jackc/pgproto3/v2 v2.3.3 | all 5 Go components | No upstream fix |

These are Harbor's own Go module dependencies. Monitor upstream Harbor releases for fixes.

### Build fixes (harbor-portal)
- Replaced `npm ci` with `npm install` — Harbor 2.15.1 release archive has a stale
  `package-lock.json` (missing cytoscape@3.34.0 and d3-selection@3.0.0)
- Added `python3 build-essential` to apt-get install — required for `@parcel/watcher` native module
- Added `NODE_OPTIONS=--max_old_space_size=4096` — Angular 16 production AOT build requires >2GB
- Fixed COPY path: `dist/` (was `dist/harbor/`) — angular.json outputPath is `"dist"`

### Initial (2026-06-11)
- Forked from upstream Harbor 2.15.1
- Source: https://codeload.github.com/goharbor/harbor/legacy.tar.gz/refs/tags/v2.15.1
- SHA256: 2e2276073da9745e8f82588a2b94be4990e64499a4418ae481a78c45585ac36b (computed locally)
- License: Apache-2.0
- Build mode: DAG / multi-component (source build)
- Components: harbor-core, harbor-jobservice, harbor-registryctl, harbor-exporter, harbor-db-migrator, harbor-portal
- Registry: localhost:5000 (Zot)
