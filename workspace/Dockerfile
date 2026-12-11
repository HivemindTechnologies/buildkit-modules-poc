# syntax=docker/dockerfile:1
# Generated from workspace/dependencies.yaml via gomplate. Do not edit manually.
FROM coder-baseimage:poc

USER root
RUN --mount=type=bind,from=coder-mod-go-md2man:poc,target=/tmp/mod-0 \
    --mount=type=bind,from=coder-mod-team-cli:poc,target=/tmp/mod-1 \
set -eu; \
    DEBS="$(find /tmp/mod-0 /tmp/mod-1 -name '*.deb')"; \
    test -n "$DEBS"; \
    apt-get update; \
    apt-get install -y --no-install-recommends $DEBS ripgrep; \
    rm -rf /var/lib/apt/lists/*
USER coder
