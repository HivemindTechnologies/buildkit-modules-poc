# syntax=docker/dockerfile:1
# Generated from workspace/dependencies.yaml via gomplate. Do not edit manually.
FROM registry.gitlab.com/none-group9304947/dalec-buildkit-poc/baseimage:1.0.0

USER root
RUN --mount=type=bind,from=registry.gitlab.com/none-group9304947/dalec-buildkit-poc/modules/go-md2man:2.0.3-1,target=/tmp/mod-0 \
    --mount=type=bind,from=registry.gitlab.com/none-group9304947/dalec-buildkit-poc/modules/team-cli:0.1.0-1,target=/tmp/mod-1 \
set -eu; \
    DEBS="$(find /tmp/mod-0 /tmp/mod-1 -name '*.deb')"; \
    test -n "$DEBS"; \
    apt-get update; \
    apt-get install -y --no-install-recommends $DEBS ripgrep; \
    rm -rf /var/lib/apt/lists/*
USER coder
