#!/usr/bin/env bash
# Installs host-owned opencode-box launchers into ~/.local/bin and non-secret runtime
# templates into ~/.cache/opencode-box/runtime (outside all container mounts).
# ZERO secret files are created on host disk.
set -euo pipefail

DOTFILES="${HOME}/dotfiles"
SRC_DIR="${DOTFILES}/mac/opencode-box"
BIN_DIR="${HOME}/.local/bin"
CACHE_DIR="${HOME}/.cache/opencode-box"
CONFIG_DIR="${CACHE_DIR}/runtime"
EXCHANGE_DIR="${CACHE_DIR}/exchange"
SCREENSHOTS_DIR="${HOME}/projects/screenshots"

mkdir -p "$BIN_DIR" "$CONFIG_DIR" "$EXCHANGE_DIR" "$SCREENSHOTS_DIR"
chmod 0700 "$CONFIG_DIR" "$EXCHANGE_DIR"

# Remove any legacy plaintext secret files or old launcher names if they exist.
rm -f "${CONFIG_DIR}/secrets.env" "${CONFIG_DIR}/secrets.local.env" "${CONFIG_DIR}/workspace.env"
rm -f "${BIN_DIR}/oc-host"

for f in oc-box opencode-box; do
	install -m 0755 "${SRC_DIR}/bin/${f}" "${BIN_DIR}/${f}"
done
ln -sf "${BIN_DIR}/oc-box" "${BIN_DIR}/oc"
ln -sf "${BIN_DIR}/oc-box" "${BIN_DIR}/opencode"

install -m 0600 "${SRC_DIR}/compose.yml" "${CONFIG_DIR}/compose.yml"
install -m 0644 "${SRC_DIR}/egress-allowlist.txt" "${CONFIG_DIR}/egress-allowlist.base.txt"
[ -f "${CONFIG_DIR}/egress-allowlist.txt" ] || install -m 0644 "${SRC_DIR}/egress-allowlist.txt" "${CONFIG_DIR}/egress-allowlist.txt"
install -m 0600 "${SRC_DIR}/secrets.conf" "${CONFIG_DIR}/secrets.conf"
[ -f "${CONFIG_DIR}/services.conf" ] || install -m 0600 "${SRC_DIR}/services.conf" "${CONFIG_DIR}/services.conf"

# Ensure ~/.config/opencode/memory is a real git repo before Compose mounts .git/{hooks,config}:ro
# (otherwise Docker would create empty root-owned directories on a fresh machine).
MEMORY_DIR="${HOME}/.config/opencode/memory"
if [ ! -f "${MEMORY_DIR}/.git/config" ]; then
	mkdir -p "$MEMORY_DIR"
	git -C "$MEMORY_DIR" init -q
	mkdir -p "${MEMORY_DIR}/.git/hooks"
fi

echo "[opencode-box] Installed launchers to ${BIN_DIR}/{oc,opencode,oc-box,opencode-box}"
echo "[opencode-box] Installed non-secret runtime config to ${CONFIG_DIR} (0 secret files on disk)"
echo "[opencode-box] Next: run 'opencode-box provision' (or 'opencode-box sync && opencode-box update')"
