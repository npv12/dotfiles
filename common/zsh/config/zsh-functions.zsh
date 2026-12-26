#!/usr/bin/env zsh

# YT Download
function yt-download() {
    yt-dlp -ciwx --audio-format mp3 --audio-quality 0 -o "%(playlist_index&{} - |)s%(title)s - %(uploader)s - %(upload_date)s.%(ext)s" $1
}

# Just used for testing
function timezsh() {
    for i in $(seq 1 10); do time zsh -i -c exit; done
}

function del-hist() {
    LC_ALL=C sed -i '' "/$1/d" "$HISTFILE"
}

# Proton Pass lookup with the old `pass` syntax: tokens/openai is the item tokens-openai.
# Usage: pass [ls] | pass [show] <name> [field]
function pass() {
    local vault="Development"
    local token

    # Automatically reauthenticate
    if ! command pass-cli info >/dev/null 2>&1; then
        token=$(security find-generic-password -a "$USER" -s "proton-pass-pat" -w) || return 1
        PROTON_PASS_PERSONAL_ACCESS_TOKEN="$token" command pass-cli login >&2 || return 1
    fi

    case "${1:-ls}" in
        ls|list)
            command pass-cli item list "$vault"
            return
            ;;
        show)
            shift
            ;;
    esac

    [[ -n "$1" ]] || return 1
    command pass-cli item view "pass://$vault/${1//\//-}/${2:-password}"
}
