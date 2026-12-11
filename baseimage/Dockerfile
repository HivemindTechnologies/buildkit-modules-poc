# syntax=docker/dockerfile:1
FROM debian:bookworm-slim

RUN apt-get update && \
    apt-get install -y --no-install-recommends \
      ca-certificates \
      curl \
      sudo && \
    rm -rf /var/lib/apt/lists/*

# Create non-root Coder user (UID 1000).
# At runtime in Kubernetes, /home/coder is mounted as a persistent volume,
# so modules must install system-wide (via .deb packages into /usr, /opt, /etc).
RUN useradd --create-home --uid 1000 --shell /bin/bash coder && \
    echo "coder ALL=(ALL) NOPASSWD:ALL" > /etc/sudoers.d/coder && \
    chmod 0440 /etc/sudoers.d/coder

# Ensure non-login interactive bash shells also source /etc/profile.d/*.sh
RUN printf '\nfor f in /etc/profile.d/*.sh; do [ -r "$f" ] && . "$f"; done\n' >> /etc/bash.bashrc

USER coder
WORKDIR /home/coder
