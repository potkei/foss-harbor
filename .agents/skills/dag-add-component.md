# Skill: DAG Add Component

Add a new compiled component to an existing multi-component build DAG.

## Purpose
Scaffold a new component Dockerfile, register it in `build.dag.yml`, wire patches,
and update the CI pipeline — without touching existing components.

## Prerequisites
- `build.dag.yml` exists at repo root (DAG mode active)
- User has component details ready: name, language, source archive / sub-path, dependencies

## Steps

### Step 1 — Collect Component Details

Ask the user:

```
1.  Component name?
    → e.g. core, jobservice, portal, trivy-adapter

2.  Language / build tool?
    → AI auto-detects from archive if user can point to the component sub-directory.
    → Otherwise: Go / C / Java / Rust / Node.js / Python?

3.  Source: same upstream archive as other components, or separate archive?
    → same archive (sub-directory within it)
    → separate archive (provide URL + SHA256)

4.  Does this component depend on a previously built component?
    → yes: which component(s)? (must already exist in build.dag.yml)
    → no: independent (parallel batch)

5.  Does this component produce compiled artifacts for downstream components?
    → yes: describe what it produces (shared libs, proto stubs, headers)
    → no

6.  Build strategy?
    → source (default) / binary fallback (requires tech lead approval)
```

### Step 2 — Create Component Folder and Dockerfiles

Create the component root-level folder and copy the root templates:

```bash
# Naming: {project}-{component}/  e.g. harbor-core/, harbor-ui/, harbor-base/
mkdir -p {project}-{component}/patches

cp source.Dockerfile  {project}-{component}/source.Dockerfile
cp binary.Dockerfile  {project}-{component}/binary.Dockerfile
touch {project}-{component}/patches/.gitkeep
```

Customise `{project}-{component}/source.Dockerfile`:
- If same upstream archive as other components: adjust the archive URL ARG and the component sub-directory path in the extract step.
- If separate archive: update `ARG UPSTREAM_ARCHIVE_URL` and `ARG UPSTREAM_SHA256`.
- Uncomment the build section matching the detected language (Go, CMake, Maven, Node.js, etc.).
- If this component depends on another: uncomment Stage 0 and the `COPY --from=component-artifacts` lines in Stage 3.
- Update `COPY patches/` to just `COPY patches/` (since patches/ is inside the component folder, build context is the component folder).

**Key ARG to set when there is an upstream component dependency:**
```dockerfile
ARG UPSTREAM_COMPONENT_IMAGE=    # set by build.dag.yml at build time via --build-arg
```

**Uncomment Stage 0:**
```dockerfile
FROM ${UPSTREAM_COMPONENT_IMAGE} AS component-artifacts
```

**Add in Stage 3 (builder):**
```dockerfile
# Adjust paths to match the upstream component's output layout
COPY --from=component-artifacts /compiled/shared-libs /usr/local/lib/
COPY --from=component-artifacts /compiled/protos /build/source/vendor/protos/
```

### Step 3 — Register in build.dag.yml

Add the new component entry. The `folder` field tells the DAG builder where to find the Dockerfile and set the build context:

```yaml
  - name: {project}-{component}
    folder: {project}-{component}              # root-level component folder
    dockerfile: {project}-{component}/source.Dockerfile
    strategy: source
    image: "{{ registry }}/{{ project }}/{component}"
    depends_on: [{upstream_component}]         # empty list [] if no deps
    build_args:
      UPSTREAM_COMPONENT_IMAGE: "{{ registry }}/{{ project }}/{upstream_component}:{{ version }}"
    # produces_artifacts: true  (uncomment if downstream components COPY from this image)
```

### Step 5 — Verify DAG topology

After adding the entry, verify there are no cycles:
```bash
# Manually trace: if A→B→C→A exists, that is a cycle — fix depends_on.
# CI will also fail with a cycle error on first run.
```

Execution batch assignment (manual check):
- Batch 1: components with `depends_on: []`
- Batch 2: components whose all deps are in Batch 1
- Batch N: components whose all deps are in Batch N-1

### Step 6 — Update CHANGELOG.md

```markdown
## [Unreleased]
### Added
- {component} component added to DAG build
- Source: {archive_url or "sub-directory of {project} archive"}
- Language: {language}
- Depends on: {upstream_component or "none (parallel)"}
```

### Step 5 — Lint and verify

```bash
# Lint the new Dockerfile
docker run --rm -i hadolint/hadolint < {project}-{component}/source.Dockerfile

# Build the component directly (for quick local test)
docker build \
  --build-arg UPSTREAM_COMPONENT_IMAGE={upstream_image}:{version} \
  -f {project}-{component}/source.Dockerfile \
  -t {project}-{component}:local .

# Or run the full DAG build (builds all components in dependency order)
.cicd/docker-resources/scripts/build-dag.sh \
  --dag build.dag.yml \
  --registry localhost:5000 \
  --version dev \
  --git-ref $(git rev-parse --short HEAD)
```

## Validation

- [ ] `{project}-{component}/source.Dockerfile` created and language section uncommented
- [ ] Stage 0 + COPY --from=component-artifacts uncommented (if has upstream dep)
- [ ] `{project}-{component}/patches/` directory created with `.gitkeep`
- [ ] Component registered in `build.dag.yml` with `folder`, `dockerfile`, `depends_on`
- [ ] No dependency cycles introduced (trace manually or check CI DAG error)
- [ ] Dockerfile passes hadolint
- [ ] Component builds successfully (standalone or with upstream component image)
- [ ] CHANGELOG updated

## Related

- CONSTITUTION.md §Multi-Component / DAG Builds
- `build.dag.yml` — DAG definition at repo root
- Skill: `cve-patch.md` — applying patches to a specific component
- Skill: `onboard-foss-project.md` — initial project setup
