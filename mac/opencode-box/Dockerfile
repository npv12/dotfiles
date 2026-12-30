# syntax=docker/dockerfile:1
FROM ghcr.io/astral-sh/uv:0.9.18 AS uv-bin

FROM node:24-bookworm-slim

ARG OPENCODE_VERSION=2.7.0
ARG CLAUDE_CODE_VERSION=2.1.358
ARG JUST_VERSION=1.40.0
ARG GH_VERSION=2.108.0

ENV DEBIAN_FRONTEND=noninteractive \
    LANG=C.UTF-8 \
    LC_ALL=C.UTF-8 \
    TERM=xterm-256color \
    NODE_USE_ENV_PROXY=1 \
    CLAUDE_CONFIG_DIR=/home/node/.claude \
    UV_CACHE_DIR=/home/node/.cache/uv \
    DISABLE_AUTOUPDATER=1

RUN apt-get update \
    && apt-get install -y --no-install-recommends \
        adb \
        bash \
        ca-certificates \
        curl \
        fd-find \
        git \
        jq \
        less \
        openssh-client \
        procps \
        python3 \
        python3-pip \
        python3-venv \
        ripgrep \
        sqlite3 \
    && ln -sf /usr/bin/fdfind /usr/local/bin/fd \
    && rm -rf /var/lib/apt/lists/*

COPY --from=uv-bin /uv /uvx /usr/local/bin/

RUN arch="$(dpkg --print-architecture)" \
    && case "$arch" in \
         arm64) just_arch="aarch64-unknown-linux-musl"; gh_arch="arm64"; oc_arch="arm64" ;; \
         amd64) just_arch="x86_64-unknown-linux-musl"; gh_arch="amd64"; oc_arch="x64-baseline" ;; \
         *) echo "Unsupported architecture: $arch" >&2; exit 1 ;; \
       esac \
    && curl -fsSL "https://github.com/casey/just/releases/download/${JUST_VERSION}/just-${JUST_VERSION}-${just_arch}.tar.gz" \
       | tar -xz -C /usr/local/bin just \
    && chmod 0755 /usr/local/bin/just \
    && curl -fsSL "https://github.com/cli/cli/releases/download/v${GH_VERSION}/gh_${GH_VERSION}_linux_${gh_arch}.tar.gz" \
       | tar -xz --strip-components=2 -C /usr/local/bin "gh_${GH_VERSION}_linux_${gh_arch}/bin/gh" \
    && chmod 0755 /usr/local/bin/gh \
    && /usr/local/bin/gh --version >/dev/null \
    && curl -fsSL "https://opencode.ai/files/bin/${OPENCODE_VERSION}/opencode-linux-${oc_arch}.tar.gz" \
       | tar -xz -C /usr/local/bin opencode \
    && chmod 0755 /usr/local/bin/opencode \
    && /usr/local/bin/opencode --version

RUN PLAYWRIGHT_SKIP_BROWSER_DOWNLOAD=1 npm install -g --no-audit --no-fund \
        "@anthropic-ai/claude-code@${CLAUDE_CODE_VERSION}" \
        "@playwright/mcp@0.0.68" \
    && npm cache clean --force \
    && playwright-mcp --version >/dev/null

# Bake mcp-grafana into its own venv (PyPI is blocked at runtime inside opencode-workspace).
RUN uv venv --python /usr/bin/python3 /opt/mcp-grafana-venv \
    && uv pip install --python /opt/mcp-grafana-venv/bin/python --no-cache mcp-grafana \
    && ln -sf /opt/mcp-grafana-venv/bin/mcp-grafana /usr/local/bin/mcp-grafana \
    && chmod -R a+rX /opt/mcp-grafana-venv \
    && /usr/local/bin/mcp-grafana --help >/dev/null

# Bake opensearch-mcp-server-py into its own venv (PyPI is blocked at runtime).
RUN uv venv --python /usr/bin/python3 /opt/opensearch-mcp-venv \
    && uv pip install --python /opt/opensearch-mcp-venv/bin/python --no-cache opensearch-mcp-server-py \
    && ln -sf /opt/opensearch-mcp-venv/bin/opensearch-mcp-server-py /usr/local/bin/opensearch-mcp-server-py \
    && chmod -R a+rX /opt/opensearch-mcp-venv \
    && /usr/local/bin/opensearch-mcp-server-py --help >/dev/null

# Bake OpenCode plugins (@npv12/opencode-quota, @npv12/opencode-all) into an immutable
# root-owned prefix at build time (registry.npmjs.org stays blocked at runtime).
# Placed BEFORE COPY staged-opencode so config-only rebuilds hit Docker cache in ~2s.
ARG OPENCODE_ALL_VERSION=0.2.1
RUN mkdir -p /opt/opencode-box/plugins \
    && npm --prefix /opt/opencode-box/plugins install --no-audit --no-fund --omit=dev \
        "@npv12/opencode-quota" \
        "@npv12/opencode-all@${OPENCODE_ALL_VERSION}" \
    && npm cache clean --force \
    && test -f /opt/opencode-box/plugins/node_modules/@npv12/opencode-quota/dist/index.js \
    && test -f /opt/opencode-box/plugins/node_modules/@npv12/opencode-all/dist/index.js \
    && test -f /opt/opencode-box/plugins/node_modules/@npv12/opencode-btw/dist/tui.js \
    && test -f /opt/opencode-box/plugins/node_modules/@npv12/opencode-memory-md/dist/index.js \
    && chmod -R a+rX,go-w /opt/opencode-box/plugins

# Immutable, root-owned staged OpenCode config and gitignore template.
COPY --chown=root:root staged-opencode/ /opt/opencode-box/config/
RUN chmod -R a+rX,go-w /opt/opencode-box/config

COPY --chown=root:root entrypoint.sh /usr/local/bin/opencode-workspace-entrypoint
RUN chmod 0755 /usr/local/bin/opencode-workspace-entrypoint \
    && mkdir -p \
        /home/node/.config/opencode/memory \
        /home/node/.config/opencode/opencode-quota \
        /home/node/.local/share/opencode \
        /home/node/.local/state/opencode \
        /home/node/.cache/opencode \
        /home/node/.claude \
        /home/node/.cache/uv \
    && chown -R node:node /home/node \
    && for item in opencode.jsonc AGENTS.md cli.json agents commands skills themes; do \
         if [ -e "/opt/opencode-box/config/${item}" ]; then \
           ln -sfn "/opt/opencode-box/config/${item}" "/home/node/.config/opencode/${item}"; \
         fi; \
       done \
    && chown -h root:root /home/node/.config/opencode /home/node/.config/opencode/* \
    && chown node:node /home/node/.config/opencode/memory /home/node/.config/opencode/opencode-quota \
    && chmod 0755 /home/node/.config/opencode

USER node
WORKDIR /home/node

EXPOSE 4096

ENTRYPOINT ["/usr/local/bin/opencode-workspace-entrypoint"]
