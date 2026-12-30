#!/usr/bin/env bash
# End-to-end security & functional verification suite for opencode-box.
set -euo pipefail

CONTEXT="orbstack"
CACHE_DIR="${HOME}/.cache/opencode-box"
CONFIG_DIR="${CACHE_DIR}/runtime"
PASS=0
FAIL=0

DOCKER_BIN=""
for c in /opt/homebrew/bin/docker /usr/local/bin/docker "$(type -P docker 2>/dev/null || true)"; do
	[ -n "$c" ] && [ -x "$c" ] && {
		DOCKER_BIN="$c"; break
	}
done
dk() { "$DOCKER_BIN" --context "$CONTEXT" "$@"; }

ok() {
	PASS=$((PASS + 1))
	printf '  \033[32mPASS\033[0m %s\n' "$1"
}
fail() {
	FAIL=$((FAIL + 1))
	printf '  \033[31mFAIL\033[0m %s\n' "$1"
}

check() {
	local desc="$1"; shift
	if "$@" >/dev/null 2>&1; then ok "$desc"; else fail "$desc"; fi
}

echo "=== 1. Container & Hardening State ==="
check "opencode-egress-proxy running" test "$(dk inspect --format '{{.State.Running}}' opencode-egress-proxy 2>/dev/null)" = "true"
check "opencode-workspace running" test "$(dk inspect --format '{{.State.Running}}' opencode-workspace 2>/dev/null)" = "true"
check "proxy is read-only rootfs" test "$(dk inspect --format '{{.HostConfig.ReadonlyRootfs}}' opencode-egress-proxy)" = "true"
check "workspace runs as non-root node" test "$(dk exec opencode-workspace id -un)" = "node"
check "workspace has zero capabilities" test "$(dk inspect --format '{{join .HostConfig.CapDrop ","}}' opencode-workspace)" = "ALL"
check "no Docker socket inside workspace" bash -lc "! $DOCKER_BIN --context $CONTEXT exec opencode-workspace test -e /var/run/docker.sock"

echo "=== 2. Zero Secret Files on Host Disk ==="
check "no secrets.env on host disk" test ! -e "${CONFIG_DIR}/secrets.env"
check "no secrets.local.env on host disk" test ! -e "${CONFIG_DIR}/secrets.local.env"
check "no ~/.config/opencode root mounted in workspace (memory-only)" bash -lc "! $DOCKER_BIN --context $CONTEXT inspect --format '{{range .Mounts}}{{.Source}}{{\"\n\"}}{{end}}' opencode-workspace | grep '/.config/opencode' | grep -qvE '/\.config/opencode/memory(/\.git(/(hooks|config))?)?$'"
check "no /private/tmp mounted in workspace" bash -lc "! $DOCKER_BIN --context $CONTEXT inspect --format '{{range .Mounts}}{{.Source}} {{end}}' opencode-workspace | grep -q '/private/tmp'"
check "no broker API keys in workspace env" bash -lc "! $DOCKER_BIN --context $CONTEXT exec opencode-workspace env | grep -qE '^(EXA_API_KEY|BREVO_API_KEY|FIREWORKS_API_KEY|GH_TOKEN|GRAFANA_SERVICE_ACCOUNT_TOKEN)='"

echo "=== 3. Port Bindings & Anti-DNS-Rebinding / Anti-CSWSH ==="
check "noVNC :6080 bound strictly to 127.0.0.1" bash -lc "$DOCKER_BIN --context $CONTEXT port opencode-egress-proxy 6080/tcp | grep -qx '127.0.0.1:6080'"
check "OpenCode :4096 bound to loopback or Meshnet IP (never 0.0.0.0)" bash -lc "$DOCKER_BIN --context $CONTEXT port opencode-egress-proxy 4096/tcp | grep -Eq '^(127\.0\.0\.1|100\.(6[4-9]|[7-9][0-9]|1[0-1][0-9]|12[0-7])\.[0-9]{1,3}\.[0-9]{1,3}):4096$'"
check ":4096 rejects hostile Host header (DNS rebinding)" bash -lc "test \"\$( $DOCKER_BIN --context $CONTEXT exec opencode-egress-proxy sh -lc 'wget -S -T 2 -O /dev/null --header=\"Host: evil.example:4096\" http://127.0.0.1:4096/ 2>&1 | awk \"/HTTP\\//{print \\\$2; exit}\"' )\" = '403'"
check ":4096 rejects hostile Origin header (CSWSH)" bash -lc "test \"\$( $DOCKER_BIN --context $CONTEXT exec opencode-egress-proxy sh -lc 'wget -S -T 2 -O /dev/null --header=\"Host: 127.0.0.1:4096\" --header=\"Origin: https://evil.example\" http://127.0.0.1:4096/ 2>&1 | awk \"/HTTP\\//{print \\\$2; exit}\"' )\" = '403'"
check ":4096 requires OPENCODE_PASSWORD (unauthenticated returns 401)" bash -lc "test \"\$( $DOCKER_BIN --context $CONTEXT exec opencode-egress-proxy sh -lc 'wget -S -T 2 -O /dev/null --header=\"Host: 127.0.0.1:4096\" http://127.0.0.1:4096/api/session 2>&1 | awk \"/HTTP\\//{print \\\$2; exit}\"' )\" = '401'"

echo "=== 4. Default-Deny Egress & Reverse-DNS IP-Literal Block ==="
check "blocked domain (example.com) denied via Squid" bash -lc "! $DOCKER_BIN --context $CONTEXT exec opencode-workspace curl -sf --max-time 6 https://example.com"
check "IP literal (https://1.1.1.1) denied before dstdomain (anti-rDNS bypass)" bash -lc "! $DOCKER_BIN --context $CONTEXT exec opencode-workspace curl -sf --max-time 6 https://1.1.1.1"
check "private IP (169.254.169.254) denied" bash -lc "! $DOCKER_BIN --context $CONTEXT exec opencode-workspace curl -sf --max-time 4 http://169.254.169.254/latest/meta-data/"
check "direct raw internet blocked (no default route)" bash -lc "! $DOCKER_BIN --context $CONTEXT exec opencode-workspace curl -sf --noproxy '*' --max-time 4 https://api.anthropic.com"
check "allowed domain (api.anthropic.com) reachable via Squid" bash -lc "$DOCKER_BIN --context $CONTEXT exec opencode-workspace curl -sS -o /dev/null -w '%{http_code}' --max-time 10 https://api.anthropic.com | grep -Eq '^[234]'"
check "arbitrary host port (47651) unreachable from workspace" bash -lc "! $DOCKER_BIN --context $CONTEXT exec opencode-workspace curl -sf --noproxy '*' --max-time 3 http://172.30.242.2:47651/api/health"

echo "=== 5. Read-Only Dotfiles & Git Overlays ==="
for p in "${HOME}/dotfiles/.git" "${HOME}/dotfiles/common" "${HOME}/dotfiles/mac"; do
	check "parent mountpoint pinned (blocks rename): ${p#"${HOME}"/}" bash -lc "$DOCKER_BIN --context $CONTEXT exec opencode-workspace grep -qE \" ${p} \" /proc/mounts"
done
for p in "${HOME}/dotfiles/common/opencode" "${HOME}/dotfiles/common/zsh" "${HOME}/dotfiles/common/git" "${HOME}/dotfiles/common/rex" "${HOME}/dotfiles/common/link.sh" "${HOME}/dotfiles/mac/opencode-box" "${HOME}/dotfiles/mac/install.sh" "${HOME}/dotfiles/mac/link.sh" "${HOME}/dotfiles/scripts" "${HOME}/dotfiles/.mise" "${HOME}/dotfiles/.opencode" "${HOME}/dotfiles/opencode.json" "${HOME}/dotfiles/.git/hooks" "${HOME}/dotfiles/.git/config"; do
	check "mounted read-only: ${p#"${HOME}"/}" bash -lc "$DOCKER_BIN --context $CONTEXT exec opencode-workspace grep -qE \" ${p} .*[ ,]ro[, ]\" /proc/mounts"
done
check "workspace ~/.config/opencode immutable (root-owned; cli.json/opencode.jsonc cannot be unlinked or edited)" bash -lc "$DOCKER_BIN --context $CONTEXT exec opencode-workspace sh -lc '! rm -f /home/node/.config/opencode/cli.json 2>/dev/null && ! touch /home/node/.config/opencode/rogue.json 2>/dev/null && ! touch /home/node/.config/opencode/opencode.jsonc 2>/dev/null'"

echo "=== 6. OpenCode Config, Codemode, Brokered GitHub ==="
check "opencode binary installed (v2)" bash -lc "$DOCKER_BIN --context $CONTEXT exec opencode-workspace opencode --version | grep -q '^opencode v2'"
check "memory-md enabled in staged config (FTS5, no heavy embeddings)" bash -lc "$DOCKER_BIN --context $CONTEXT exec opencode-workspace jq -e '.plugins[] | select(type==\"object\" and (.package | contains(\"opencode-all\"))) | (.options.\"memory-md\" != false)' /home/node/.config/opencode/opencode.jsonc"
check "memory dir mounted with read-only .git/{hooks,config}" bash -lc "$DOCKER_BIN --context $CONTEXT exec opencode-workspace sh -lc 'test -f /home/node/.config/opencode/memory/MEMORY.md && grep -qE \" /home/node/.config/opencode/memory/.git/hooks .*[ ,]ro[, ]\" /proc/mounts'"
check "baked plugins present (opencode-quota + opencode-all@0.2.1 + btw + memory-md)" bash -lc "$DOCKER_BIN --context $CONTEXT exec opencode-workspace sh -lc 'test -f /opt/opencode-box/plugins/node_modules/@npv12/opencode-quota/dist/index.js && test -f /opt/opencode-box/plugins/node_modules/@npv12/opencode-all/dist/index.js && test -f /opt/opencode-box/plugins/node_modules/@npv12/opencode-btw/dist/tui.js && ! test -d /opt/opencode-box/plugins/node_modules/@huggingface'"
check "full_codemode enabled in staged config" bash -lc "$DOCKER_BIN --context $CONTEXT exec opencode-workspace jq -e '.experimental.full_codemode == true' /home/node/.config/opencode/opencode.jsonc"
check "machines and codemode_agents disabled in staged config" bash -lc "$DOCKER_BIN --context $CONTEXT exec opencode-workspace jq -e '.experimental.machines == false and .experimental.codemode_agents == false' /home/node/.config/opencode/opencode.jsonc"
check "global git user.name and user.email configured" bash -lc "$DOCKER_BIN --context $CONTEXT exec opencode-workspace sh -lc 'test -n \"\$(git config --global user.name)\" && test -n \"\$(git config --global user.email)\"'"
check "git ls-remote works via brokered GH_TOKEN" bash -lc "$DOCKER_BIN --context $CONTEXT exec -w \"${HOME}/dotfiles\" opencode-workspace git ls-remote --heads origin main | grep -q refs/heads/main"
check "gh CLI works via github.localhost broker (tokenless inside workspace)" bash -lc "$DOCKER_BIN --context $CONTEXT exec -w \"${HOME}/dotfiles\" opencode-workspace sh -lc 'gh api user --jq .login | grep -q . && gh repo view --json nameWithOwner | grep -q npv12/dotfiles'"
check "adb client installed and connected to host adb server via :5037 bridge" bash -lc "$DOCKER_BIN --context $CONTEXT exec opencode-workspace adb devices | grep -q '^List of devices attached'"

echo ""
echo "Summary: ${PASS} passed, ${FAIL} failed"
[ "$FAIL" -eq 0 ]
