# Harbor 2.15.1 — DAG Build Architecture

## Overview

Harbor is a multi-component project. Each component compiles independently from the same
upstream source archive. The DAG (Directed Acyclic Graph) pipeline builds all 6 components
in parallel (single batch), then the Helm chart deploys them alongside externally-pulled
infrastructure images.

```
Source archive: github.com/goharbor/harbor v2.15.1
         │
         ├─── harbor-core          → localhost:5000/harbor/core:2.15.1-r1
         ├─── harbor-jobservice    → localhost:5000/harbor/jobservice:2.15.1-r1
         ├─── harbor-registryctl   → localhost:5000/harbor/registryctl:2.15.1-r1
         ├─── harbor-exporter      → localhost:5000/harbor/exporter:2.15.1-r1
         ├─── harbor-db-migrator   → localhost:5000/harbor/db-migrator:2.15.1-r1
         └─── harbor-portal        → localhost:5000/harbor/portal:2.15.1-r1
```

All 6 components have no inter-build dependencies (`depends_on: []`) so they build in
parallel in a single CI batch.

---

## Component Map

| Component | Source path in archive | Runtime base | Port |
|---|---|---|---|
| `harbor-core` | `./core/` | distroless/static-debian12 | 8080 |
| `harbor-jobservice` | `./jobservice/` | distroless/static-debian12 | 8080 |
| `harbor-registryctl` | `./registryctl/` | distroless/static-debian12 | 8080 |
| `harbor-exporter` | `./cmd/exporter/` | distroless/static-debian12 | 9090 |
| `harbor-db-migrator` | `./cmd/standalone-db-migrator/` | distroless/static-debian12 | — |
| `harbor-portal` | `./src/portal/` | nginx:1.27-alpine | 80/443 |

### External images (pulled, not compiled in this repo)

| Image | Source | Notes |
|---|---|---|
| `zot` / Harbor registry | `ghcr.io/project-zot/zot-linux-amd64` | OCI-native registry backend |
| `postgresql` | `postgres:16-alpine` | Metadata database |
| `redis` | `redis:7-alpine` | Job queue cache |
| `nginx` (proxy) | `nginx:1.27-alpine` | Frontend reverse proxy (not portal) |

---

## Build DAG Definition (`build.dag.yml`)

```yaml
version: "1"
project: harbor
default_strategy: source

components:
  - name: harbor-core
    folder: harbor-core
    dockerfile: harbor-core/source.Dockerfile
    strategy: source
    image: "localhost:5000/harbor/core"
    depends_on: []

  - name: harbor-jobservice
    folder: harbor-jobservice
    dockerfile: harbor-jobservice/source.Dockerfile
    strategy: source
    image: "localhost:5000/harbor/jobservice"
    depends_on: []

  - name: harbor-registryctl
    folder: harbor-registryctl
    dockerfile: harbor-registryctl/source.Dockerfile
    strategy: source
    image: "localhost:5000/harbor/registryctl"
    depends_on: []

  - name: harbor-exporter
    folder: harbor-exporter
    dockerfile: harbor-exporter/source.Dockerfile
    strategy: source
    image: "localhost:5000/harbor/exporter"
    depends_on: []

  - name: harbor-db-migrator
    folder: harbor-db-migrator
    dockerfile: harbor-db-migrator/source.Dockerfile
    strategy: source
    image: "localhost:5000/harbor/db-migrator"
    depends_on: []

  - name: harbor-portal
    folder: harbor-portal
    dockerfile: harbor-portal/source.Dockerfile
    strategy: source
    image: "localhost:5000/harbor/portal"
    depends_on: []
```

---

## Build Steps

### Step 1 — Jenkins detects DAG mode

`build.dag.yml` exists at repo root → `IS_DAG=true` → CI calls `build-dag.sh` instead of
single-component build.

### Step 2 — `build-dag.sh` resolves build order

The script reads `build.dag.yml` with `yq`, topological-sorts the component list, and groups
components into dependency batches:

| Batch | Components | Runs |
|---|---|---|
| 1 | harbor-core, harbor-jobservice, harbor-registryctl, harbor-exporter, harbor-db-migrator, harbor-portal | In parallel (`&` + `wait`) |

Since all components have `depends_on: []`, there is only one batch. All 6 build simultaneously.

### Step 3 — Per-component Docker build

For each component `build-dag.sh` runs:

```bash
docker build \
  -f {component}/source.Dockerfile \
  --build-arg UPSTREAM_VERSION=2.15.1 \
  --build-arg OUR_VERSION=2.15.1-r1 \
  --build-arg VCS_REF=$(git rev-parse HEAD) \
  --build-arg BUILD_DATE=$(date -u +%Y-%m-%dT%H:%M:%SZ) \
  -t localhost:5000/harbor/{component}:2.15.1-r1 \
  {component}/
```

Each `source.Dockerfile` does:

1. **Download** — `curl -fsSL` the upstream archive from GitHub (`v2.15.1`)
2. **Verify** — `sha256sum` against pinned hash in `package.json`
3. **Extract** — `tar -xzf` into `/build/source/`
4. **Apply patches** — `patches/verify.sh` (no-op at initial onboard)
5. **Compile** — `go build -trimpath -ldflags="-s -w"` targeting the component subdirectory
6. **Copy binary** — distroless final stage copies only the compiled binary
7. **Label** — OCI labels set (`org.opencontainers.image.*`)

**harbor-portal** follows a different build path:
1. Download + extract same archive
2. `cd src/portal && npm ci`
3. `npm run build -- --configuration production`
4. Final stage: `nginx:1.27-alpine` serving `dist/harbor-portal/`

### Step 4 — CVE scan gate

After all builds complete, `scan-cve.sh` runs Trivy against each produced image.
`scan-aggregate.sh --fail-on-critical` blocks release if any critical/high CVE is found.

### Step 5 — Push to registry

On `main` branch success, `release.sh` pushes all 6 images:

```
localhost:5000/harbor/core:2.15.1-r1
localhost:5000/harbor/jobservice:2.15.1-r1
localhost:5000/harbor/registryctl:2.15.1-r1
localhost:5000/harbor/exporter:2.15.1-r1
localhost:5000/harbor/db-migrator:2.15.1-r1
localhost:5000/harbor/portal:2.15.1-r1
```

---

## Folder Structure

```
foss-harbor/
├── build.dag.yml                   ← DAG definition
├── package.json                    ← upstream metadata + registry config
├── source.Dockerfile               ← root-level template (not used directly in DAG)
├── binary.Dockerfile               ← fallback template
│
├── harbor-core/
│   ├── source.Dockerfile           ← builds ./core/
│   ├── binary.Dockerfile
│   └── patches/
│       └── .gitkeep
│
├── harbor-jobservice/
│   ├── source.Dockerfile           ← builds ./jobservice/
│   ├── binary.Dockerfile
│   └── patches/
│
├── harbor-registryctl/
│   ├── source.Dockerfile           ← builds ./registryctl/
│   ├── binary.Dockerfile
│   └── patches/
│
├── harbor-exporter/
│   ├── source.Dockerfile           ← builds ./cmd/exporter/
│   ├── binary.Dockerfile
│   └── patches/
│
├── harbor-db-migrator/
│   ├── source.Dockerfile           ← builds ./cmd/standalone-db-migrator/
│   ├── binary.Dockerfile
│   └── patches/
│
├── harbor-portal/
│   ├── source.Dockerfile           ← Node.js/Angular + nginx:1.27-alpine
│   ├── binary.Dockerfile
│   └── patches/
│
└── helm/
    ├── Chart.yaml
    ├── values.yaml
    └── templates/
        ├── _helpers.tpl
        ├── deployment.yaml
        ├── service.yaml
        ├── serviceaccount.yaml
        └── ingress.yaml
```

---

## Helm Chart

### Chart metadata (`helm/Chart.yaml`)

```yaml
apiVersion: v2
name: harbor-fork
description: Managed fork of Harbor 2.15.1 with CVE patches
version: 1.0.0
appVersion: "2.15.1-r1"
```

`version` is the chart version (bump on chart structure changes).
`appVersion` is the deployed image tag (bumped on each Harbor release).

### Key values (`helm/values.yaml`)

```yaml
image:
  registry: localhost:5000
  repository: harbor
  tag: "2.15.1-r1"
```

Each component deployment references `{{ .Values.image.registry }}/{{ .Values.image.repository }}/{{ component }}:{{ .Values.image.tag }}`.

### Full Harbor deployment topology

A production Helm release requires one Deployment (or StatefulSet) per component. The
templates directory contains the boilerplate single-component template — extend it with
Harbor-specific per-component values as the chart matures.

Recommended per-component Helm structure (future work):

```
helm/values.yaml
  core:
    replicaCount: 2
    resources: { limits: { cpu: 1, memory: 512Mi } }
    service: { port: 8080 }

  jobservice:
    replicaCount: 1
    resources: { limits: { cpu: 500m, memory: 256Mi } }

  registryctl:
    replicaCount: 1

  exporter:
    replicaCount: 1
    service: { port: 9090 }

  dbMigrator:
    # run as Job, not Deployment
    runAsJob: true

  portal:
    replicaCount: 2
    service: { port: 80 }
    ingress:
      enabled: true
      host: harbor.company.internal
```

### Helm deploy commands

```bash
# Install to harbor namespace
helm upgrade --install harbor ./helm \
  --namespace harbor \
  --create-namespace \
  --set image.registry=localhost:5000 \
  --set image.tag=2.15.1-r1

# Dry run (template preview)
helm template harbor ./helm \
  --namespace harbor \
  --set image.registry=localhost:5000 \
  --set image.tag=2.15.1-r1

# Uninstall
helm uninstall harbor --namespace harbor
```

---

## Known Issues / Notes

| Issue | Detail |
|---|---|
| **Go 1.25.x CVE** | Harbor 2.15.1 `go.mod` requires `go 1.25.9`. Team policy prohibits 1.25.x due to stdout CVE. Pinned to `golang:1.25.9-bookworm` with WARNING comment. Revisit when Harbor bumps to `go 1.26+` and `golang:1.26.x-bookworm` is available. |
| **Registry** | Currently using Zot (`localhost:5050`). Trivy scan uses Zot endpoint. Will switch to Harbor's own registry once deployed. |
| **helm/templates** | Boilerplate single-component templates — need Harbor-specific per-component deployment manifests before production use. |
| **db-migrator** | Should run as a Kubernetes `Job` (pre-upgrade hook), not a `Deployment`. Template currently generates a Deployment — override with `runAsJob: true` when chart is extended. |

---

## Related

- `build.dag.yml` — DAG component definition
- `.cicd/docker-resources/scripts/build-dag.sh.txt` — DAG build runner
- `.agents/skills/dag-add-component.md` — how to add a new component
- `CHANGELOG.md` — version history
