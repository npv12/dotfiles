# zsh-ai-cmd

Natural language to shell commands with ghost text preview.

## Install

Requires `curl`, `jq`, and an API key for one of the supported providers. All of them speak the OpenAI Chat Completions API.

This copy lives in dotfiles at `common/zsh/config/plugins/zsh-ai-cmd` and is loaded by `common/zsh/zshrc`. To try it standalone:

| Provider     | `ZSH_AI_CMD_PROVIDER` | Key env var          | Default model                       |
| ------------ | --------------------- | -------------------- | ----------------------------------- |
| OpenAI       | `openai` (default)    | `OPENAI_API_KEY`     | `gpt-5.4-nano`                      |
| OpenRouter   | `openrouter`          | `OPENROUTER_API_KEY` | `nvidia/nemotron-3.5-super-vl:free` |
| OpenCode Go  | `opencode`            | `OPENCODE_API_KEY`   | `deepseek-v4.1-flash`               |

```sh
source ~/dotfiles/common/zsh/config/plugins/zsh-ai-cmd/zsh-ai-cmd.plugin.zsh

export ZSH_AI_CMD_PROVIDER='openai'
export OPENAI_API_KEY='sk-...' # pragma: allowlist secret
```

## Usage

1. Type a natural language description
2. Press `Ctrl+Z` to request a suggestion
3. Ghost text appears showing the command: `find large files → find . -size +100M`
4. Press `Tab` or `→` to accept, or keep typing to dismiss

When the model sees more than one reasonable approach, the ghost text shows a
cycle counter (`⟲ 1/3`). Press `Ctrl+Z` again to cycle through the
alternatives, then `Tab` to accept the one showing.

Destructive suggestions (`rm`, `kill`, `sed -i`, history rewrites) are tinted
red and marked with `⚠` so you notice before accepting.

API errors (bad key, unknown model, rate limits) are shown in the minibuffer
under the prompt; your input is left untouched.

## Configuration

```sh
ZSH_AI_CMD_PROVIDER='openai'                 # openai, openrouter, opencode
ZSH_AI_CMD_MODEL=''                          # Empty = provider default (table above)
ZSH_AI_CMD_BASE_URL=''                       # Override the provider's chat completions URL
ZSH_AI_CMD_TIMEOUT=60                        # Request timeout in seconds
ZSH_AI_CMD_API_KEY_COMMAND=''                # Command printing the API key, see below
ZSH_AI_CMD_KEY='^z'                          # Trigger key
ZSH_AI_CMD_HIGHLIGHT='fg=8'                  # Ghost text style (region_highlight format)
ZSH_AI_CMD_HIGHLIGHT_DESTRUCTIVE='fg=red'    # Ghost text style for destructive suggestions
ZSH_AI_CMD_DEBUG=false                       # Log requests and responses
ZSH_AI_CMD_LOG=/tmp/zsh-ai-cmd.log           # Debug log path
```

`ZSH_AI_CMD_BASE_URL` lets the `openai` provider target any other
OpenAI-compatible endpoint.

### Provider specifics

- **OpenAI** uses strict `json_schema` structured output and `max_completion_tokens`.
- **OpenRouter** sends `HTTP-Referer` and `X-Title` attribution headers and uses `json_object` mode, since free models rarely support strict schemas.
- **OpenCode Go** rejects requests without an `x-opencode-session` header and asks clients to send their own `User-Agent`. The plugin sends `User-Agent: zsh-ai-cmd/<version>` and one session id per shell, so the shared system prompt stays cacheable. Use a personal API key from the [OpenCode Console](https://opencode.ai/console).

## API Key Retrieval

The key is read from `<PROVIDER>_API_KEY` (for example `OPENROUTER_API_KEY`).
If that is unset, `ZSH_AI_CMD_API_KEY_COMMAND` runs with `${provider}` expanded
to the provider name, and the first line of its output is used:

```sh
# pass
export ZSH_AI_CMD_API_KEY_COMMAND='pass show tokens/${provider}' # pragma: allowlist secret

# GNOME Keyring
export ZSH_AI_CMD_API_KEY_COMMAND='secret-tool lookup service ${provider}' # pragma: allowlist secret

# macOS Keychain
export ZSH_AI_CMD_API_KEY_COMMAND='security find-generic-password -s ${provider}-api-key -w' # pragma: allowlist secret

# 1Password CLI
export ZSH_AI_CMD_API_KEY_COMMAND='op read op://Private/${provider}-api-key' # pragma: allowlist secret
```

Use single quotes so `${provider}` expands at call time. Output is sanitized
(control characters stripped) and the key is cached for the shell session.

## Programmatic Use

`_zsh_ai_cmd_chat` sends a system and user prompt to the configured provider
and prints the raw reply. Pass `json` as the third argument to request a JSON
object response:

```zsh
_zsh_ai_cmd_chat "You are a helpful assistant." "What is 2+2?"
_zsh_ai_cmd_chat 'Return {"title": string} as JSON.' "$diff" json | jq -r .title
```
