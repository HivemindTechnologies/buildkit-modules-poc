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

1. **`modules` repo CI**: Builds each `modules/<name>/dalec.yml` with `--target=bookworm/deb` and pushes `<registry>/modules/<name>:<version>` (e.g. `2.0.3-1`).
2. **`workspace` repo `Dockerfile`**: Pins `<registry>/baseimage:<tag>` and `<registry>/modules/<name>:<tag>` in `RUN --mount=type=bind,from=...`.
3. **Renovate**: Automatically opens PRs to workspace repos whenever `baseimage` or a Dalec module image publishes a new tag.
