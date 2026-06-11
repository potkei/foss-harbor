# Changelog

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
