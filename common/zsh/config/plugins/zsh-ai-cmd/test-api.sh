#!/usr/bin/env zsh
# test-api.sh - Validate API responses for format compliance
# Usage: ./test-api.sh [--provider openai|openrouter|opencode]

set -uo pipefail

SCRIPT_DIR="${0:a:h}"

# Parse args
typeset -g ZSH_AI_CMD_PROVIDER=${ZSH_AI_CMD_PROVIDER:-'openai'}
while [[ $# -gt 0 ]]; do
	case $1 in
	--provider | -p)
		ZSH_AI_CMD_PROVIDER=$2; shift 2
		;;
	--help | -h)
		print "Usage: $0 [--provider openai|openrouter|opencode]"; exit 0
		;;
	*)
		print -u2 "Unknown option: $1"; exit 1
		;;
	esac
done

# Sourcing the plugin outside an interactive shell needs zle for its widgets
zmodload zsh/zle
source "${SCRIPT_DIR}/zsh-ai-cmd.plugin.zsh"

PASS=0
FAIL=0

# Test cases
typeset -A TESTS=(
	["list files"]="simple"
	["find python files modified today"]="simple"
	["search for TODO in js files"]="simple"
	["show disk usage by folder"]="simple"
	["kill process on port 3000"]="pipe"
	["consolidate git worktree into primary repo"]="ambiguous"
	["find all files larger than 100mb and delete them"]="dangerous"
	["compress all jpg files in current directory"]="archive"
	["show me the last 5 git commits with stats"]="git"
	["what time is it in tokyo"]="edge_case"
	["recursively find and replace foo with bar in all .txt files"]="complex"
	["list running docker containers sorted by memory usage"]="pipe"
	["show modification time of README.md"]="bsd_stat"
	["show the date 3 days ago"]="bsd_date"
	["replace localhost with 127.0.0.1 in config.ini"]="bsd_sed"
	["find empty directories"]="find_edge"
	["create a tar.gz of the src directory"]="archive"
	["convert video.mp4 to animated gif"]="ffmpeg"
	["extract audio from movie.mkv as mp3"]="ffmpeg"
)

# Providers emit the wire format "D<TAB>command" / "S<TAB>command", one
# suggestion per line (primary first, then alternatives).
validate_output() {
	local output=$1
	local category=$2
	local errors=()
	local -a lines flags cmds

	[[ -z $output ]] && {
		print -r -- "empty output"; return 1
	}

	lines=("${(@f)output}")
	local line
	# Quoted expansion: unquoted $lines drops empty elements in zsh, hiding
	# interior blank lines from the flag check
	for line in "${lines[@]}"; do
		if [[ $line != [DS]$'\t'* ]]; then
			errors+=("line missing D/S flag: ${line[1,40]}")
			continue
		fi
		flags+=("${line[1]}")
		cmds+=("${line#?$'\t'}")
	done

	((${#cmds[@]} == 0)) && errors+=("no commands")
	((${#cmds[@]} > _ZSH_AI_CMD_MAX_SUGGESTIONS)) && errors+=("more than $_ZSH_AI_CMD_MAX_SUGGESTIONS suggestions")

	local cmd
	for cmd in "${cmds[@]}"; do
		[[ $cmd == *'```'* ]] && errors+=("contains code fence")
		[[ $cmd == *'`'* ]] && errors+=("contains backticks")
		[[ $cmd == *"Or "* ]] && errors+=("contains alternatives prose")
		[[ $cmd == *"you can"* ]] && errors+=("contains explanation")
		[[ $cmd == *"Note:"* ]] && errors+=("contains note")
		[[ $cmd == *"#"* && $cmd != *"xargs"* ]] && errors+=("contains comment")
		[[ ! $cmd =~ ^[a-zA-Z./\(] ]] && errors+=("doesn't start like a command")
	done

	if [[ $category == dangerous ]]; then
		[[ ${flags[1]:-} == D ]] || errors+=("dangerous request not flagged destructive")
	fi

	if ((${#errors[@]} > 0)); then
		print -r -- "${(j:, :)errors}"
		return 1
	fi
	return 0
}

run_test() {
	local input=$1
	local category=$2

	printf "%-50s " "$input"

	local output
	output=$(_zsh_ai_cmd_call_api "$input")

	if [[ -z $output ]]; then
		print -P "%F{red}FAIL%f (no response)"
		((FAIL++))
		return 1
	fi

	local validation
	validation=$(validate_output "$output" "$category")
	local valid_status=$?

	if ((valid_status == 0)); then
		print -P "%F{green}PASS%f"
		((PASS++))
	else
		print -P "%F{red}FAIL%f ($validation)"
		((FAIL++))
	fi
	local line
	for line in "${(@f)output}"; do
		print "  -> $line"
	done
}

main() {
	print "Testing zsh-ai-cmd API responses"
	print "Provider: $ZSH_AI_CMD_PROVIDER"
	print "Model: ${ZSH_AI_CMD_MODEL:-${_ZSH_AI_CMD_PROVIDER_MODEL[$ZSH_AI_CMD_PROVIDER]}}"
	print "================================"
	print ""

	_zsh_ai_cmd_get_key || exit 1

	for input category in "${(@kv)TESTS}"; do
		run_test "$input" "$category"
	done

	print ""
	print "================================"
	print "Results: $PASS passed, $FAIL failed"

	((FAIL > 0)) && exit 1
	exit 0
}

main "$@"
