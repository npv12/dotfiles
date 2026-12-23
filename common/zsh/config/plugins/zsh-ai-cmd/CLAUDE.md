# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project Overview

zsh-ai-cmd is a zsh plugin that translates natural language to shell commands using LLM APIs. User types a description, presses `Ctrl+Z`, and sees the suggestion as ghost text. Tab accepts, typing dismisses.

## Architecture

- `zsh-ai-cmd.plugin.zsh`: widget, ghost text, state machine, key lookup, `_zsh_ai_cmd_chat`
- `provider.zsh`: the single OpenAI-compatible HTTP client (`_zsh_ai_cmd_request`)
- `prompt.zsh`: system prompt, JSON schema, wire-format jq filter, context template

### Providers

Only OpenAI-compatible Chat Completions APIs. Set with `ZSH_AI_CMD_PROVIDER` (default `openai`).

| Provider    | Name         | Default Model                       | Key Env Var          |
| ----------- | ------------ | ----------------------------------- | -------------------- |
| OpenAI      | `openai`     | `gpt-5.4-nano`                      | `OPENAI_API_KEY`     |
| OpenRouter  | `openrouter` | `nvidia/nemotron-3.5-super-vl:free` | `OPENROUTER_API_KEY` |
| OpenCode Go | `opencode`   | `deepseek-v4.1-flash`               | `OPENCODE_API_KEY`   |

`ZSH_AI_CMD_MODEL` and `ZSH_AI_CMD_BASE_URL` override the model and URL for whichever provider is active.

Per-provider extensions live in `_zsh_ai_cmd_request`:

- **openai**: strict `json_schema` output, `max_completion_tokens` (reasoning models reject `max_tokens`)
- **openrouter**: `HTTP-Referer` / `X-Title` attribution headers, `json_object` output
- **opencode**: endpoint `https://opencode.ai/inference/go/v1/chat/completions`. Requests without `x-opencode-session` fail with `MissingSessionID`; the plugin sends one id per shell plus `User-Agent: zsh-ai-cmd/<version>`. `json_object` only (no `json_schema`). Default model is a reasoning model, hence the 4096 token budget and 60s timeout.

### API Key Retrieval

1. `<PROVIDER>_API_KEY` environment variable
2. `ZSH_AI_CMD_API_KEY_COMMAND` with `${provider}` expansion (first line of output, sanitized, cached in the env var)

### Wire Format

`_zsh_ai_cmd_call_api` asks for JSON `{command, destructive, alternatives: [{command, destructive}]}` (`$_ZSH_AI_CMD_SCHEMA`, plus a format line in `$_ZSH_AI_CMD_PROMPT_STRUCTURED` for `json_object` providers) and converts it with `$_ZSH_AI_CMD_JQ_EMIT` into one suggestion per line: `D<TAB>command` (destructive) or `S<TAB>command` (safe). The widget drops lines without a D/S flag (fail-closed). `_zsh_ai_cmd_extract` strips markdown fences some models add.

### Generic Chat API

```zsh
_zsh_ai_cmd_chat "$system_prompt" "$user_prompt"        # raw text reply
_zsh_ai_cmd_chat "$system_prompt" "$user_prompt" json   # json_object reply
```

Uses the configured provider, appends the `<context>` block to the system prompt, and prints the raw message content. Errors go to stderr with a non-zero exit.

### Core Components

**Core Flow:**

- **Widget function** `_zsh_ai_cmd_suggest`: Main entry point bound to keybinding. Captures buffer text, shows spinner, calls API, displays result as ghost text via `POSTDISPLAY`.
- **API call** `_zsh_ai_cmd_call_api`: Background curl with animated braille spinner. Uses ZLE redraw for UI updates during blocking wait.
- **Key retrieval** `_zsh_ai_cmd_get_key`: Lazy-loads API key from env var or `ZSH_AI_CMD_API_KEY_COMMAND`.
- **Errors**: the background call's stderr is captured and shown with `zle -M`; the buffer is never cleared.

**Ghost Text System:**

- **`_zsh_ai_cmd_show_ghost`**: Displays suggestion in `POSTDISPLAY`. If suggestion extends current buffer, shows suffix only. Otherwise shows `⇥ suggestion`. When multiple suggestions exist, appends a `⟲ i/n` cycle counter; destructive suggestions get a `⚠` marker and the `ZSH_AI_CMD_HIGHLIGHT_DESTRUCTIVE` tint (default `fg=red`).
- **`_zsh_ai_cmd_cycle`**: Pressing the trigger key while a suggestion is showing advances to the next alternative (wraps around).

**State Machine:**

- **`_zsh_ai_cmd_activate`**: Called after suggestion shown. Captures current Tab/right-arrow bindings, temporarily overrides them.
- **`_zsh_ai_cmd_deactivate`**: Restores original bindings, clears ghost text and state. Called on accept or buffer divergence.
- **`_zsh_ai_cmd_pre_redraw`**: Hook that detects buffer changes. If buffer diverges from suggestion, deactivates.
- **`_zsh_ai_cmd_accept`**: Tab handler. Accepts suggestion into buffer or falls through to original Tab binding.
- **`_zsh_ai_cmd_accept_arrow`**: Right arrow handler. Accepts suggestion or falls through to original binding.

## Testing

```sh
./test-api.sh                         # default provider (openai)
./test-api.sh --provider openrouter
./test-api.sh --provider opencode
./test-sanitize.sh
```

Manual testing:

```sh
source ./zsh-ai-cmd.plugin.zsh
list files modified today<Ctrl+Z>
```

Debug logging:

```sh
ZSH_AI_CMD_DEBUG=true
tail -f ${ZSH_AI_CMD_LOG:-/tmp/zsh-ai-cmd.log}
```

## Code Conventions

- Uses `command` prefix (e.g., `command curl`, `command jq`) to bypass user aliases
- All configuration via `typeset -g` globals with `ZSH_AI_CMD_` prefix
- Internal functions/variables use `_zsh_ai_cmd_` or `_ZSH_AI_CMD_` prefix
- Pure zsh where possible; external deps limited to `curl` and `jq`

## ZLE Widget Constraints

When modifying the spinner or UI code:

- `zle -R` forces redraw within widget context
- `zle -M` shows messages in minibuffer
- Background jobs need `NO_NOTIFY NO_MONITOR` to suppress job control noise
- `read -t 0.1` provides non-blocking sleep without external deps

**Dormant/Active State Machine:**
The plugin uses a state machine to avoid conflicts with other plugins (like zsh-autosuggestions):

- **Dormant** (default): Only `Ctrl+Z` trigger bound. Tab/right-arrow work normally.
- **Active** (after Ctrl+Z shows suggestion): Tab/right-arrow temporarily bound to accept. Uses `zle-line-pre-redraw` hook to detect buffer changes.
- **Deactivate** (on accept/dismiss): Restore original bindings, clear state.

`zle-line-pre-redraw` and `zle-line-finish` are registered with `add-zle-hook-widget` so frameworks that own those hooks (zsh4humans) keep working. This design avoids permanent widget wrapping, so other plugins' `self-insert` wrappers see buffer changes normally. The idempotency guard at the top prevents double-loading if the plugin is sourced multiple times.

## Release Process

zsh-ai-cmd follows **Semantic Versioning** (`vMAJOR.MINOR.PATCH`) consistent with the zsh ecosystem (zsh-autosuggestions, powerlevel10k, zoxide).

### Version Files

- **VERSION** — Single line: `v0.1.0` (for runtime version checking, see `cat VERSION`)
- **CHANGELOG.md** — Detailed changelog per version
- **git tags** — Source of truth for releases

### Releasing a New Version

#### Step 1: Prepare Changes

- Ensure all tests pass: `./test-api.sh` and `./test-sanitize.sh`
- Review commits since last release: `git log --oneline v0.1.0..HEAD`
- Update CHANGELOG.md with new version section

#### Step 2: Bump Version

Use the versioning command: `claude /versioning bump MAJOR|MINOR|PATCH`

Or manually:

```sh
# Update VERSION file
echo "v0.2.0" > VERSION

# Stage and commit
git add VERSION CHANGELOG.md
git commit -m "chore: bump version to v0.2.0"
```

#### Step 3: Tag and Push

```sh
# Create annotated tag with release notes
git tag -a v0.2.0 -m "Release v0.2.0: [feature summary]

Features:
- Feature 1
- Feature 2

Testing:
- All tests passing
- Backwards compatible"

# Push to remote
git push origin main v0.2.0
```

#### Step 4: Create GitHub Release (Optional)

```sh
# Create GitHub release from tag (adds release notes for visibility)
gh release create v0.2.0 --notes "Release v0.2.0: [summary from CHANGELOG.md]"
```

### Semantic Versioning Guide

- **MAJOR** (v1.0.0): Breaking changes to API or configuration
- **MINOR** (v0.1.0): New features, backwards compatible
- **PATCH** (v0.1.1): Bug fixes, no new features

Examples:

- New provider (backwards compatible) → MINOR
- Provider normalization (bug fix) → PATCH
- Change API key lookup order → MAJOR

### Checking Current Version

```sh
# Check VERSION file
cat VERSION

# Verify git tags
git describe --tags --abbrev=0
```

### Testing Before Release

```sh
./test-sanitize.sh
./test-api.sh --provider openai
./test-api.sh --provider openrouter

# Manual testing
ZSH_AI_CMD_DEBUG=true source ./zsh-ai-cmd.plugin.zsh
```
