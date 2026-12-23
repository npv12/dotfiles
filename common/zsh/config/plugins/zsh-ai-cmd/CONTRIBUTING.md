# Contributing

## Setup

1. Clone the repo
2. Source the plugin: `source ./zsh-ai-cmd.plugin.zsh`
3. Type a natural language description, press Ctrl+Z

## Testing

Tests are integration tests that hit real APIs. Run them locally before
submitting:

    ./test-api.sh                         # default (openai)
    ./test-api.sh --provider openrouter   # specific provider
    ./test-sanitize.sh                    # output sanitization

Enable debug logging:

    ZSH_AI_CMD_DEBUG=true
    tail -f /tmp/zsh-ai-cmd.log

## What makes a good PR

- **Small and focused.** One feature or fix per PR. Bulk changes get closed.
- **Tested.** Show test output and describe manual testing in the PR.
- **Considered.** Think about edge cases: what happens when the API is
  slow, returns unexpected output, or is unreachable?
- **Conventional.** Read the existing code first. Use `command` prefix for
  external calls, `_zsh_ai_cmd_` for internal names, `typeset -g` for
  config. Pure zsh where possible.

## Adding a provider

Only OpenAI-compatible Chat Completions APIs are supported. All request
logic lives in `provider.zsh`. To add a provider:

- Add its URL, default model and key URL to the `_ZSH_AI_CMD_PROVIDER_*`
  maps in `provider.zsh`
- Add any extra headers to the `case` in `_zsh_ai_cmd_request`
- Document it in `README.md` and run `./test-api.sh --provider <name>`
