# BuildKit + Dalec Modular Workspace PoC

This PoC demonstrates how to use **Dalec** (`ghcr.io/project-dalec/dalec/frontend:latest`) as a BuildKit frontend to build modular `.deb` package images that compose cleanly into a Coder workspace image using standard `docker buildx`.

## Layout

```text
dalec-buildkit-poc/
├── docker-bake.hcl               # Orchestrates local PoC build graph without a remote registry
├── baseimage/
│   └── Dockerfile                # Debian bookworm-slim base with non-root coder user (UID 1000)
├── modules/
│   ├── go-md2man/dalec.yml       # Builds a Go binary from Git source + gomod into a .deb
│   └── team-cli/dalec.yml        # Packages an inline script + declares runtime apt deps (jq, git)
└── workspace/
    ├── dependencies.yaml         # Team-facing metadata file (baseimage, Dalec modules, extra apt)
    ├── Dockerfile.tmpl           # Standard Go text/template (gomplate) for workspace/Dockerfile
    └── Dockerfile                # Rendered output from dependencies.yaml + Dockerfile.tmpl
```

## Run the PoC Locally

> Requires Docker with BuildKit (`docker buildx`). Ensure a `docker-container` builder is active if `--mount` across bake targets or Dalec frontend caching needs it.

### 1. Edit team dependencies & render `workspace/Dockerfile` with `gomplate`

Teams only edit `workspace/dependencies.yaml` (`baseimage`, `modules`, `apt`) and render `workspace/Dockerfile` using [`gomplate`](https://docs.gomplate.ca/):

```bash
cd dalec-buildkit-poc
gomplate -c .=workspace/dependencies.yaml -f workspace/Dockerfile.tmpl -o workspace/Dockerfile
```

Or without installing `gomplate` locally (using the official image):

```bash
docker run --rm -v "$PWD":/work -w /work hairyhenderson/gomplate:stable \
  -c .=workspace/dependencies.yaml -f workspace/Dockerfile.tmpl -o workspace/Dockerfile
```

In CI, you can fail if `workspace/Dockerfile` is out of sync:

```bash
diff -u workspace/Dockerfile <(gomplate -c .=workspace/dependencies.yaml -f workspace/Dockerfile.tmpl)
```

### 2. Build everything with `docker buildx bake`

```bash
docker buildx bake --load
```

*(If behind a corporate proxy, pass standard BuildKit proxy args: `--set '*.args.HTTP_PROXY=...' --set '*.args.HTTPS_PROXY=...'`.)*

#### Run the build on rootless BuildKit in Kubernetes (no privileged pods)

`k8s/buildkitd.yaml` runs `moby/buildkit:rootless` (non-root UID 1000, `privileged: false`). It needs unconfined seccomp/AppArmor for user namespaces; on clusters with user-namespace support, use `hostUsers: false` with `RuntimeDefault` seccomp instead. Use it as a remote builder; bake, Dalec and `RUN --mount` work unchanged:

```bash
kubectl apply -f k8s/buildkitd.yaml
kubectl -n buildkit port-forward svc/buildkitd 1234:1234 &
docker buildx create --name k8s-rootless --driver remote tcp://localhost:1234 --use
docker buildx bake --load   # or --push with registry-qualified tags in production
```

The daemon is unauthenticated, so keep it ClusterIP-only or add mTLS. For CI pods, the same `docker buildx create --driver remote tcp://buildkitd.buildkit:1234` works, so the CI pods themselves need no special permissions. Kaniko is not needed (see `../dalec-kaniko-poc` for the Kaniko-compatible variant).

#### Migrating CI from Kaniko (GitLab)

`.gitlab-ci.yml` follows the [GitLab Kaniko-to-BuildKit migration guide](https://docs.gitlab.com/ci/docker/using_buildkit/#migrate-from-kaniko-to-buildkit), using daemonless `moby/buildkit:rootless` jobs:

- `entrypoint: [""]` and `BUILDKITD_FLAGS: --oci-worker-no-process-sandbox` on every job.
- Registry auth written manually to `~/.docker/config.json` (no automatic login in rootless mode).
- Registry-based cache (`--import-cache` / `--export-cache ... mode=max`) per image.
- Optional private CA via a `CA_CERT` file variable: `buildkitd.toml` plus `SSL_CERT_FILE`. The rootless image has no system CA store.
- Proxy and mirror settings are noted in the file's comments (`--opt build-arg:http_proxy=...`, `--config buildkit.toml`).
- Dalec modules build with `--frontend dockerfile.v0 --opt filename=dalec.yml --opt target=bookworm/deb` and are published as `$PUBLISH_REGISTRY/modules/<name>:<version>-<revision>`.
- `workspace/dependencies.yaml` pins fully-qualified registry refs (`registry.gitlab.com/none-group9304947/dalec-buildkit-poc/...`; replace with your registry and set `PUBLISH_REGISTRY` to match). The workspace job pulls them directly, so it needs no `--opt context:` overrides. Modules and baseimage must be published before the workspace job runs. `docker-bake.hcl` maps the same names to local targets so local builds still work.

Runner pods need unconfined seccomp/AppArmor, as in `k8s/buildkitd.yaml`. This pipeline is untested against a real GitLab runner.

### 3. Verify the composed workspace image

```bash
docker run --rm coder-workspace:poc bash -lc 'whoami && go-md2man --help | head -n 3 && team-cli && rg --version | head -n 1'
```

Expected behavior:
- Runs as `coder` (`UID 1000`).
- `go-md2man` and `team-cli` are installed under `/usr/bin` via `dpkg`/`apt`.
- `jq` and `git` were automatically installed by `apt-get` because `team-cli/dalec.yml` declared them under `dependencies.runtime`.

### 3. Alternative: Build standalone `.deb` or minimal container directly

Extract `.deb` files locally:
```bash
docker buildx build -f modules/team-cli/dalec.yml --target=bookworm/deb --output=./_out modules/team-cli
```

Build a standalone minimal container straight from the same Dalec spec:
```bash
docker buildx build -f modules/team-cli/dalec.yml --target=bookworm/container -t team-cli:standalone --load modules/team-cli
```

## Mapping This to Multi-Repo Production

Workspace teams own one file, `dependencies.yaml`. Everything else is owned by the platform team.

| Repo | Owner | Contents |
|---|---|---|
| `modules` | Platform | `modules/<name>/dalec.yml`; CI builds each with `--target=bookworm/deb` (rootless BuildKit) and publishes `<registry>/modules/<name>:<version>-<revision>` (e.g. `2.0.3-1`). |
| `baseimage` | Platform | `baseimage/Dockerfile`; CI publishes `<registry>/baseimage:<tag>`. |
| `workspace-ci` | Platform | `Dockerfile.tmpl` and a reusable CI template (`workspace.gitlab-ci.yml`) that renders the Dockerfile with `gomplate` and builds it with rootless BuildKit. |
| `workspace-<team>` | Each team | `dependencies.yaml` and a `.gitlab-ci.yml` that includes the template. |

Example workspace repo:

```yaml
# dependencies.yaml
baseimage: registry.gitlab.com/none-group9304947/dalec-buildkit-poc/baseimage:1.0.0
modules:
  - registry.gitlab.com/none-group9304947/dalec-buildkit-poc/modules/go-md2man:2.0.3-1
apt: [ripgrep]
```

```yaml
# .gitlab-ci.yml
include:
  - project: platform/workspace-ci
    ref: v1 # pin the template version so changes are opt-in
    file: workspace.gitlab-ci.yml
```

Notes:
- **Rendering in CI:** the template renders the Dockerfile at build time, so it is not committed to workspace repos and there is no sync check. Publish it as a CI artifact if teams need to inspect it.
- **No bake in workspace repos:** `docker-bake.hcl` and its `contexts` only serve this single-repo PoC. Workspace repos use fully-qualified pinned registry refs, which need no mapping.
- **Renovate:** opens PRs against `dependencies.yaml` when `baseimage` or a module publishes a new tag. A custom regex manager is needed for the `modules` list.
- **Registry access:** the workspace job's token must be able to pull the base image and module images.
- **Status:** the `workspace-ci` template and example workspace repo are not built yet. This PoC's `.gitlab-ci.yml` is the starting point (the `check-rendered-dockerfile` job would be replaced by a render step).

## Backstage Integration (design only, not built)

[Backstage](https://backstage.io) would be the catalog and self-service layer in front of the multi-repo model above. Nothing in the build pipeline changes, because `dependencies.yaml` is already the single team-facing file.

1. **Catalog**
   - Add a `catalog-info.yaml` to each module repo (`Component`, type `workspace-module`), the base image, and each workspace repo (type `workspace-image`).
   - Express usage with `spec.dependsOn`. Generate it from `dependencies.yaml` in CI, or with a custom entity processor, so the graph shows which workspaces use which module.
   - The GitLab/CI plugins show pipeline runs per entity.
2. **Scaffolder (self-service)**
   - A Software Template asks for team name, base image, modules (an `EntityPicker` filtered to `type=workspace-module`) and extra apt packages.
   - It creates the GitLab repo from a skeleton: `dependencies.yaml`, a `.gitlab-ci.yml` that includes the `workspace-ci` template, and `catalog-info.yaml`. It then registers the entity.
3. **Day-two changes**
   - Renovate keeps pinned tags current.
   - Adding or removing a module is a merge request against `dependencies.yaml`; a second template or scaffolder action can open it.
4. **Optional extras**
   - TechDocs for module READMEs.
   - Link the SBOM and provenance attestations from the entity page, or feed them to a tool like Dependency-Track.
   - Link each workspace entity to its Coder template.
