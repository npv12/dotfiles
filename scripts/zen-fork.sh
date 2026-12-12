#!/usr/bin/env bash
# Install the npv12 Zen fork on macOS.
set -euo pipefail

REPO="npv12/Sine"
APP="/Applications/Zen.app"
ZEN_ROOT="$HOME/Library/Application Support/zen"
NEBULA_MARKER="chrome/sine-mods/Nebula"
WORK_DIR=""

log() { printf '%s\n' "$*"; }
die() {
	printf 'error: %s\n' "$*" >&2
	exit 1
}

usage() {
	cat <<'EOF'
Usage: zen-fork.sh install

Downloads the latest release, verifies package checksums, and installs Sine
plus Nebula when it is already in the default profile.

Environment:
  ZEN_FORK_RELEASE  Release tag to install (default: latest release).
  ZEN_FORK_PKG_DIR  Use packages from this directory instead of downloading.
EOF
}

profile_dir() {
	local default
	[[ -f "$ZEN_ROOT/installs.ini" ]] || return 1
	default=$(awk -F= '$1 == "Default" { print $2; exit }' "$ZEN_ROOT/installs.ini")
	[[ -n $default ]] || return 1
	case "$default" in
	/*) printf '%s\n' "$default" ;;
	*) printf '%s\n' "$ZEN_ROOT/$default" ;;
	esac
}

require_ready() {
	[[ "$(uname -s)" == "Darwin" ]] || die "this task supports macOS only"
	[[ -d $APP ]] || die "Zen is not installed at $APP"
	if pgrep -x zen >/dev/null 2>&1; then
		die "quit Zen completely, then rerun"
	fi
}

verify_checksums() {
	local dir=$1
	local sums=()
	local sum
	while IFS= read -r sum; do
		sums+=("$sum")
	done < <(find "$dir" -maxdepth 1 -name '*.pkg.sha256' -print)
	((${#sums[@]} > 0)) || die "no .pkg.sha256 files found in $dir"
	(
		cd "$dir" || exit 1
		shasum -a 256 -c "${sums[@]##*/}" >/dev/null
	) || die "package checksum verification failed"
}

install_packages() {
	local dir=$1
	local sine nebula profile
	sine=$(find "$dir" -maxdepth 1 -name 'Sine-Reinstall-*.pkg' -print -quit)
	[[ -n $sine ]] || die "Sine installer not found in $dir"
	log "Installing $(basename "$sine")"
	sudo /usr/sbin/installer -pkg "$sine" -target /

	if profile=$(profile_dir) && [[ -d "$profile/$NEBULA_MARKER" ]]; then
		nebula=$(find "$dir" -maxdepth 1 -name 'Nebula-Update-*.pkg' -print -quit)
		if [[ -n $nebula ]]; then
			log "Installing $(basename "$nebula")"
			sudo /usr/sbin/installer -pkg "$nebula" -target /
		else
			log "Nebula installer not found; skipped"
		fi
	else
		log "Nebula is not installed in the default profile; skipped"
	fi

	[[ -f "$APP/Contents/Resources/config.js" ]] ||
		die "bootloader is still missing after installation"
	log "Sine bootloader installed. Restart Zen."
}

do_install() {
	require_ready

	if [[ -n ${ZEN_FORK_PKG_DIR:-} ]]; then
		[[ -d $ZEN_FORK_PKG_DIR ]] || die "ZEN_FORK_PKG_DIR is not a directory"
		verify_checksums "$ZEN_FORK_PKG_DIR"
		install_packages "$ZEN_FORK_PKG_DIR"
		return
	fi

	command -v gh >/dev/null 2>&1 || die "gh is required to download the release"
	WORK_DIR=$(mktemp -d "${TMPDIR:-/tmp}/zen-fork.XXXXXX")
	trap 'rm -rf "${WORK_DIR:-}"' EXIT
	if [[ -n ${ZEN_FORK_RELEASE:-} ]]; then
		log "Downloading release $ZEN_FORK_RELEASE"
		gh release download "$ZEN_FORK_RELEASE" --repo "$REPO" --dir "$WORK_DIR" \
			--pattern '*.pkg' --pattern '*.pkg.sha256'
	else
		log "Downloading latest release"
		gh release download --repo "$REPO" --dir "$WORK_DIR" \
			--pattern '*.pkg' --pattern '*.pkg.sha256'
	fi
	verify_checksums "$WORK_DIR"
	install_packages "$WORK_DIR"
}

case "${1:-}" in
install) do_install ;;
help | -h | --help) usage ;;
*)
	usage
	exit 1
	;;
esac
