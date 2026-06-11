# Skill: Onboard FOSS Project

Scaffold a new FOSS project into this boilerplate template from scratch.

## Purpose
Walk through onboarding a new upstream FOSS project: collect details, translate script files
from `.txt` to executable, fill in all template placeholders, create initial release branch.

## Prerequisites
- Repository created from template: `gh repo create <name> --template potkei/foss-ai-boilerplate-template`
- User has upstream project details ready (or can look them up)

## Steps

### Step 1 — Collect Project Details
Ask the user these questions in order. Skip questions 8 and 9 — the AI auto-detects those.

```
1.  Build mode?
    → single-component  (one FOSS project, one set of root Dockerfiles)
    → DAG / multi-component  (project has multiple compiled components — e.g. harbor, istio)

2.  FOSS project name?
    → e.g. nginx, redis, harbor, curl

3.  Upstream version to pin?
    → e.g. 1.27.3

4.  Archive download URL?
    → e.g. https://nginx.org/download/nginx-1.27.3.tar.gz
    → If private/internal: ask for a local file path instead — skip auto-detection steps below.

5.  Archive format?
    → tar.gz / tar.bz2 / tar.xz / zip

6.  SHA256 checksum?
    → paste from upstream release page
    → If not published by upstream: leave blank — AI will compute it after downloading (see Step 3).
    → If private archive with no checksum at all: set sha256 to "UNVERIFIED" and warn user.

7.  GPG signature available?
    → yes (provide .asc URL) / no

8.  [SKIP — AI auto-detects from archive in Step 3]
    Project language & build tool

9.  [SKIP — AI auto-detects from archive in Step 3]
    License

10. Default build strategy?
    → source (default) / binary

11. Container registry namespace?
    → e.g. registry.company.com/infra

12. Kubernetes namespace?
    → e.g. infra, platform

13. DAG mode only: list of components?
    → e.g. harbor-base, harbor-core, harbor-ui, harbor-jobservice
    → AI will create {project}-{component}/ folders at repo root for each
```

### Step 2 — Translate Script Files
All scripts are stored as `.txt` to bypass enterprise file extension blocks.
Translate them back to original extensions:

```bash
# Find all .sh.txt files and translate
find . -name "*.sh.txt" | while read f; do
  target="${f%.txt}"
  cp "$f" "$target"
  chmod +x "$target"
  echo "Translated: $f → $target"
done

# Find all .py.txt files and translate
find . -name "*.py.txt" | while read f; do
  target="${f%.txt}"
  cp "$f" "$target"
  chmod +x "$target"
  echo "Translated: $f → $target"
done

# Find all .bat.txt files and translate (Windows)
find . -name "*.bat.txt" | while read f; do
  target="${f%.txt}"
  cp "$f" "$target"
  echo "Translated: $f → $target"
done
```

> Note: The `.txt` originals are kept — they are the source of truth in the repo.
> The translated files are gitignored (listed in `.gitignore`).

### Step 3 — Detect Build System, License, and SHA256

#### 3a. Download and inspect the archive

For public archives:
```bash
# Download to temp file (needed for SHA256 + listing)
curl -sL "<archiveUrl>" -o /tmp/upstream-archive

# List archive root (adjust flag for format)
# tar.gz:   tar -tzf /tmp/upstream-archive | head -80
# tar.bz2:  tar -tjf /tmp/upstream-archive | head -80
# tar.xz:   tar -tJf /tmp/upstream-archive | head -80
# zip:      unzip -l /tmp/upstream-archive | head -80
```

For private archives: ask the user to place the file at `/tmp/upstream-archive` and provide the path.

#### 3b. Compute SHA256 if not provided by upstream

```bash
shasum -a 256 /tmp/upstream-archive     # macOS
sha256sum /tmp/upstream-archive          # Linux
```

Use this computed value as `sha256` in `package.json`.
Warn the user: "SHA256 computed locally — verify against a second trusted source if possible."
If the archive is private with no trusted checksum source, set `sha256` to `"UNVERIFIED"` and
add a `CHANGELOG` note: `⚠ SHA256 unverified — private archive, no upstream checksum published`.

#### 3c. Detect build system

Apply the detection table from CONSTITUTION §Language & Build Tool Detection.
Match signal files in the archive root listing:

```
go.mod              → Go       / go build   / source.Dockerfile
Cargo.toml          → Rust     / cargo       / source.Dockerfile
CMakeLists.txt      → C/C++    / CMake       / source.Dockerfile
configure or configure.ac → C/C++ / Autotools / source.Dockerfile
meson.build         → C/C++    / Meson       / source.Dockerfile
Makefile (only)     → C/C++    / Make        / source.Dockerfile
pom.xml             → Java     / Maven       / source.Dockerfile
build.gradle*       → Java     / Gradle      / source.Dockerfile
pyproject.toml      → Python   / uv/poetry   / source.Dockerfile
setup.py (no pyproject) → Python / setuptools / source.Dockerfile
package.json        → Node.js  / npm/yarn    / source.Dockerfile
Gemfile             → Ruby     / Bundler     / source.Dockerfile
*.csproj or *.sln   → .NET     / dotnet      / source.Dockerfile
composer.json       → PHP      / Composer    / source.Dockerfile
```

Ask the user only if:
- No signal found in archive root (try one level deeper first)
- Two conflicting signals exist

Record: `DETECTED_LANG`, `DETECTED_BUILD_TOOL`, `DOCKERFILE_TO_USE`

#### 3d. Detect license

Scan archive listing for known license file names:
```
LICENSE, LICENSE.txt, LICENSE.md, LICENSE.rst  → read first line or filename pattern
COPYING, COPYING.txt                            → usually GPL variant
MIT-LICENSE, MIT.txt                            → MIT
APACHE-2.0                                      → Apache-2.0
```

If found, extract the SPDX identifier from the filename pattern or first line.
If not found or ambiguous: ask the user.

**Report to the user** before continuing:
```
Detected:
  Language:   Go
  Build tool: go build
  Dockerfile: source.Dockerfile
  License:    MIT
  SHA256:     abc123... (from upstream) | computed locally | UNVERIFIED
```

### Step 4 — Fill Template Placeholders
Update these files with collected and detected values:

**`package.json`:**
```json
{
  "name": "<foss-name>-fork",
  "version": "<upstream_version>-r1",
  "upstream": {
    "name": "<foss-name>",
    "version": "<upstream_version>",
    "archiveUrl": "<archive_url>",
    "archiveFormat": "<format>",
    "sha256": "<sha256>",
    "gpgUrl": "<gpg_url or null>",
    "language": "<DETECTED_LANG>",
    "buildTool": "<DETECTED_BUILD_TOOL>",
    "license": "<DETECTED_LICENSE>"
  },
  "registry": "<registry_namespace>",
  "k8sNamespace": "<k8s_namespace>"
}
```

**`source.Dockerfile`** (use `DOCKERFILE_TO_USE` from detection — it will always be `source.Dockerfile`):
- Set `ARG BUILDER_IMAGE` to match detected language (see CONSTITUTION §Builder Base Images)
- Uncomment the build section matching the detected language (Go, CMake, Maven, etc.)
- Remove commented-out sections for other languages
- Set `ARG UPSTREAM_ARCHIVE_URL=<archive_url>`
- Set `ARG UPSTREAM_SHA256=<sha256>`
- Set `ARG UPSTREAM_VERSION=<upstream_version>`

**`binary.Dockerfile`:**
- Uncomment Method A/B/C/D matching the upstream binary distribution
- Set `ARG BINARY_URL` and `ARG BINARY_SHA256` (for Method A)

**`helm/Chart.yaml`:**
- Set `name: <foss-name>-fork`
- Set `version: 1.0.0`
- Set `appVersion: <upstream_version>-r1`

**`helm/values.yaml`:**
- Set `image.repository: <registry_namespace>/<foss-name>`
- Set `image.tag: <upstream_version>-r1`

**`CHANGELOG.md`:**
```markdown
## [<upstream_version>-r1] - <today>
### Initial
- Forked from upstream <foss-name> <upstream_version>
- Source: <archive_url>
- SHA256: <sha256>  [computed locally if not published upstream]
- License: <license>
```

**`README.md`:** Replace all `<PLACEHOLDER>` values.

**`sonar-project.properties`:**
- Set `sonar.projectKey=<foss-name>-fork`
- Set `sonar.projectName=<foss-name> (patched fork)`

### Step 5 — Create Initial Release Branch
```bash
git checkout -b release/<upstream_version>-r1
git add .
git commit -m "chore: initial onboard of <foss-name> <upstream_version>"
git push -u origin release/<upstream_version>-r1
```

### Step 6 — Verify Setup
```bash
# Dry run — verify no patches fail (patches/ is empty at this point, so this is a no-op)
./patches/verify.sh

# Lint Dockerfiles
docker run --rm -i hadolint/hadolint < source.Dockerfile
docker run --rm -i hadolint/hadolint < binary.Dockerfile

# Verify build compiles (source build)
BUILD_STRATEGY=source ./build.sh
```

## Validation
- [ ] All placeholder values filled in `package.json`, Dockerfiles, Helm, README
- [ ] Language, build tool, and license detected and recorded in `package.json`
- [ ] SHA256 verified (or UNVERIFIED noted in CHANGELOG with explanation)
- [ ] Script `.txt` files translated to executable equivalents
- [ ] `release/<upstream_version>-r1` branch created and pushed
- [ ] `source.Dockerfile` and `binary.Dockerfile` pass hadolint
- [ ] Source build compiles successfully
- [ ] CHANGELOG has initial entry
- [ ] If multi-component: `build.dag.yml` created and `dag-add-component` skill run per component

## DAG Mode Note
If build mode = DAG / multi-component:
1. Create `build.dag.yml` at repo root (copy template, fill `project:` field).
2. For each component, run `dag-add-component` skill to create `{project}-{component}/` folder.
3. CI auto-detects DAG mode via presence of `build.dag.yml`.

## Related
- Skill: `dag-add-component.md`
- Doc: `docs/onboarding.md`
- Script: `init.sh` (wrapper that calls this skill interactively)
