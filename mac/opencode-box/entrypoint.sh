#!/usr/bin/env bash
# Initializes immutable staged OpenCode config, pre-warmed plugin cache, and
# brokered GitHub git/gh access, then runs `opencode serve` as the main process.
set -euo pipefail

DATA_DIR="/home/node/.local/share/opencode"
STATE_DIR="/home/node/.local/state/opencode"
CACHE_DIR="/home/node/.cache/opencode"
STAGED="/opt/opencode-box/config"
BAKED_CACHE="/opt/opencode-box/cache"

mkdir -p \
	"$DATA_DIR" \
	"$STATE_DIR" \
	"$CACHE_DIR" \
	/home/node/.claude \
	/home/node/.cache/uv

# Seed pre-warmed npm plugins into writable cache if missing (registry.npmjs.org is blocked at runtime).
if [ -d "${BAKED_CACHE}/npm/@npv12" ] && [ ! -d "${CACHE_DIR}/npm/@npv12" ]; then
	mkdir -p "${CACHE_DIR}/npm"
	cp -a "${BAKED_CACHE}/npm/." "${CACHE_DIR}/npm/"
fi

# Git identity + global gitignore + brokered HTTPS rewrite for GitHub
# (GH_TOKEN lives ONLY inside opencode-egress-proxy — never inside opencode-workspace).
if [ -f "${STAGED}/gitignore" ]; then
	ln -sfn "${STAGED}/gitignore" /home/node/.gitignore
	git config --global core.excludesfile /home/node/.gitignore
fi
if [ -f "${STAGED}/git-user.conf" ]; then
	while IFS='=' read -r k v; do
		[ -n "$k" ] && [ -n "$v" ] || continue
		case "$k" in
		name) git config --global user.name "$v" ;;
		email) git config --global user.email "$v" ;;
		esac
	done <"${STAGED}/git-user.conf"
fi
# Optional per-directory work git identities mounted read-only from Proton Pass [git] sync.
rm -f /home/node/.gitconfig-id-* 2>/dev/null || true
if [ -f /etc/opencode-box/git-identities.conf ]; then
	idx=0
	while IFS='|' read -r gdir gname gemail; do
		[ -n "$gdir" ] && [ -n "$gname" ] && [ -n "$gemail" ] || continue
		idx=$((idx + 1))
		id_file="/home/node/.gitconfig-id-${idx}"
		git config --file "$id_file" user.name "$gname"
		git config --file "$id_file" user.email "$gemail"
		git config --global "includeIf.gitdir:${gdir}.path" "$id_file"
	done </etc/opencode-box/git-identities.conf
fi
git config --global --unset-all url.http://172.30.242.2:8080/github/.insteadOf 2>/dev/null || true
git config --global --unset-all url.http://github.localhost/.insteadOf 2>/dev/null || true
git config --global url."http://github.localhost/".insteadOf "https://github.com/"
git config --global --add url."http://github.localhost/".insteadOf "git@github.com:"
# libcurl resolves *.localhost to loopback and ignores /etc/hosts; pin it directly to the broker.
git config --global http.curloptResolve "github.localhost:80:172.30.242.2"
git config --global safe.directory '*'

# Route `gh` CLI through opencode-egress-proxy's github.localhost broker (tokenless inside container).
# `gh` treats `github.localhost` as plain HTTP (`http://api.github.localhost`), where the proxy
# injects the real GH_TOKEN over TLS to `https://api.github.com`.
mkdir -p /home/node/.config/gh
cat >/home/node/.config/gh/hosts.yml <<'EOF'
github.localhost:
    user: opencode-box-broker
    oauth_token: broker-injected
    git_protocol: https
EOF
chmod 0600 /home/node/.config/gh/hosts.yml

# Fail closed if OPENCODE_PASSWORD was not injected from Proton Pass.
if [ -z "${OPENCODE_PASSWORD:-}" ]; then
	echo "[opencode-workspace] Error: OPENCODE_PASSWORD is empty; refusing to start unauthenticated server." >&2
	exit 1
fi

if [ "$#" -gt 0 ]; then
	exec "$@"
fi

exec opencode serve --hostname 0.0.0.0 --port 4096
