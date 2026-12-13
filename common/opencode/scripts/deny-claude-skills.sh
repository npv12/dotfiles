#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../../.." && pwd)"
CONFIG_PATH="$ROOT/common/opencode/opencode.jsonc"
OPENCODE_SKILLS_DIR="$ROOT/common/opencode/skills"
CLAUDE_SKILLS_DIR="$HOME/.claude/skills"

SYNC_SKILLS=(pdf xlsx pptx docx)

START_MARKER='    // claude-skills:start (managed by mise run opencode:deny-claude-skills)'
END_MARKER='    // claude-skills:end'

find_claude_skill_dir() {
	local skill_id="$1"
	[[ -d $CLAUDE_SKILLS_DIR ]] || return 1
	local match
	match="$(find "$CLAUDE_SKILLS_DIR" -maxdepth 7 \( -name '.*' -o -name 'node_modules' \) -prune -o -type f -path "*/$skill_id/SKILL.md" -print -quit)"
	[[ -n $match ]] || return 1
	dirname "$match"
}

sync_skills() {
	local synced=0
	for skill_id in "${SYNC_SKILLS[@]}"; do
		local src_dir
		if src_dir="$(find_claude_skill_dir "$skill_id")"; then
			mkdir -p "$OPENCODE_SKILLS_DIR/$skill_id"
			rsync -a --delete "$src_dir/" "$OPENCODE_SKILLS_DIR/$skill_id/"
			synced=$((synced + 1))
		else
			echo "Warning: Claude skill '$skill_id' not found under $CLAUDE_SKILLS_DIR" >&2
		fi
	done
	echo "Synced $synced/${#SYNC_SKILLS[@]} Claude skills (${SYNC_SKILLS[*]})."
}

discover_skill_ids() {
	local base="$1"
	[[ -d $base ]] || return 0
	{
		find "$base" -maxdepth 1 -type f -name '*.md' ! -name '.*' -exec basename {} .md \;
		find "$base" -maxdepth 7 \( -name '.*' -o -name 'node_modules' \) -prune -o -type f -name 'SKILL.md' -print |
			while IFS= read -r path; do
				basename "$(dirname "$path")"
			done
	} | sort -u
}

sync_skills

tmp_dir="$(mktemp -d)"
trap 'rm -rf "$tmp_dir"' EXIT

discover_skill_ids "$CLAUDE_SKILLS_DIR" >"$tmp_dir/claude.txt"
discover_skill_ids "$OPENCODE_SKILLS_DIR" >"$tmp_dir/opencode.txt"
comm -23 "$tmp_dir/claude.txt" "$tmp_dir/opencode.txt" >"$tmp_dir/deny.txt"

block_file="$tmp_dir/block.txt"
{
	printf '%s\n' "$START_MARKER"
	while IFS= read -r skill_id; do
		[[ -n $skill_id ]] || continue
		printf '    { "action": "skill", "resource": "%s", "effect": "deny" },\n' "$skill_id"
	done <"$tmp_dir/deny.txt"
	printf '%s\n' "$END_MARKER"
} >"$block_file"

out_file="$tmp_dir/opencode.jsonc"
if grep -Fq "$START_MARKER" "$CONFIG_PATH"; then
	awk -v start="$START_MARKER" -v end="$END_MARKER" -v bfile="$block_file" '
    $0 == start {
      while ((getline line < bfile) > 0) print line
      close(bfile)
      in_block = 1
      next
    }
    in_block && $0 == end {
      in_block = 0
      next
    }
    !in_block { print }
  ' "$CONFIG_PATH" >"$out_file"
else
	awk -v bfile="$block_file" '
    { print }
    !done && $0 == "  \"permissions\": [" {
      while ((getline line < bfile) > 0) print line
      close(bfile)
      done = 1
    }
  ' "$CONFIG_PATH" >"$out_file"
fi

deny_count="$(wc -l <"$tmp_dir/deny.txt" | tr -d ' ')"
skipped_count="$(comm -12 "$tmp_dir/claude.txt" "$tmp_dir/opencode.txt" | wc -l | tr -d ' ')"

if cmp -s "$CONFIG_PATH" "$out_file"; then
	echo "No changes ($deny_count Claude skills already denied)."
else
	mv "$out_file" "$CONFIG_PATH"
	echo "Updated $CONFIG_PATH: denied $deny_count Claude skills (skipped $skipped_count overridden by opencode)."
fi
