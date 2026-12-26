#!/usr/bin/env zsh
# provider.zsh - OpenAI-compatible chat completions client
# Providers differ only by URL, default model, extra headers and output mode.

typeset -gA _ZSH_AI_CMD_PROVIDER_URL=(
  openai     'https://api.openai.com/v1/chat/completions'
  openrouter 'https://openrouter.ai/api/v1/chat/completions'
  opencode   'https://opencode.ai/inference/go/v1/chat/completions'
)

typeset -gA _ZSH_AI_CMD_PROVIDER_MODEL=(
  openai     'gpt-5.4-nano'
  openrouter 'nvidia/nemotron-3.5-super-vl:free'
  opencode   'hy4-flash'
)

typeset -gA _ZSH_AI_CMD_PROVIDER_KEY_URL=(
  openai     'https://platform.openai.com/api-keys'
  openrouter 'https://openrouter.ai/keys'
  opencode   'https://opencode.ai/console'
)

# OpenCode Go rejects requests without a stable x-opencode-session and asks
# clients to identify themselves via User-Agent. One id per shell keeps the
# shared system prompt cacheable across requests.
typeset -g _ZSH_AI_CMD_SESSION="zsh-ai-cmd-$$-$RANDOM$RANDOM"

_zsh_ai_cmd_provider() {
  local provider=${(L)ZSH_AI_CMD_PROVIDER}
  if [[ -z ${_ZSH_AI_CMD_PROVIDER_URL[$provider]} ]]; then
    print -u2 "zsh-ai-cmd: unknown provider '$ZSH_AI_CMD_PROVIDER' (use ${(j:, :)${(@ok)_ZSH_AI_CMD_PROVIDER_URL}})"
    return 1
  fi
  REPLY=$provider
}

# Usage: _zsh_ai_cmd_request <system> <user> [text|json|schema]
# Prints the raw message content. schema falls back to json_object on
# providers or models that cannot be relied on for strict json_schema.
_zsh_ai_cmd_request() {
  emulate -L zsh
  local system=$1 user=$2 format=${3:-text}
  local REPLY
  _zsh_ai_cmd_provider || return 1
  local provider=$REPLY
  local url=${ZSH_AI_CMD_BASE_URL:-${_ZSH_AI_CMD_PROVIDER_URL[$provider]}}
  local model=${ZSH_AI_CMD_MODEL:-${_ZSH_AI_CMD_PROVIDER_MODEL[$provider]}}
  local key_var=${(U)provider}_API_KEY

  local -a headers=(
    -H 'Content-Type: application/json'
    -H "Authorization: Bearer ${(P)key_var:-}"
    -H "User-Agent: zsh-ai-cmd/$_ZSH_AI_CMD_VERSION"
  )
  case $provider in
    openrouter) headers+=(-H 'HTTP-Referer: https://github.com/npv12/zsh-ai-cmd' -H 'X-Title: zsh-ai-cmd') ;;
    opencode)   headers+=(-H "x-opencode-session: $_ZSH_AI_CMD_SESSION") ;;
  esac

  [[ $format == schema && $provider != openai ]] && format=json
  # OpenAI rejects max_tokens on reasoning models
  local tokens_field=max_tokens
  [[ $provider == openai ]] && tokens_field=max_completion_tokens
  # Hy4 thinks by default: 15s+ per command, and it can use up max_tokens before answering
  local effort=''
  [[ $model == hy4* ]] && effort=none

  local payload
  payload=$(command jq -nc \
    --arg model "$model" \
    --arg system "$system" \
    --arg user "$user" \
    --arg format "$format" \
    --arg tokens_field "$tokens_field" \
    --arg effort "$effort" \
    --argjson schema "$_ZSH_AI_CMD_SCHEMA" \
    '{
      model: $model,
      messages: [{role: "system", content: $system}, {role: "user", content: $user}]
    }
    + {($tokens_field): 4096}
    + if $effort != "" then {reasoning_effort: $effort} else {} end
    + if $format == "schema" then
        {response_format: {type: "json_schema", json_schema: {name: "shell_command", schema: $schema, strict: true}}}
      elif $format == "json" then
        {response_format: {type: "json_object"}}
      else {} end')

  local response
  response=$(command curl -sS --max-time $ZSH_AI_CMD_TIMEOUT "${headers[@]}" -d "$payload" "$url" 2>&1)
  local curl_status=$?

  if [[ $ZSH_AI_CMD_DEBUG == true ]]; then
    {
      print -- "=== $(date '+%Y-%m-%d %H:%M:%S') [$provider] $url ==="
      print -- "--- REQUEST ---"
      command jq . <<< "$payload"
      print -- "--- RESPONSE ---"
      command jq . <<< "$response" 2>/dev/null || print -r -- "$response"
      print
    } >>$ZSH_AI_CMD_LOG
  fi

  if (( curl_status )); then
    print -u2 "zsh-ai-cmd [$provider]: ${response:-curl exited with $curl_status}"
    return 1
  fi

  local content
  content=$(print -r -- "$response" | command jq -er '.choices[0].message.content // empty' 2>/dev/null)
  if [[ -z $content ]]; then
    local error
    error=$(print -r -- "$response" | command jq -r '.error.message // .error // empty' 2>/dev/null)
    print -u2 "zsh-ai-cmd [$provider]: ${error:-${response[1,200]:-empty response}}"
    return 1
  fi
  print -r -- "$content"
}

_zsh_ai_cmd_key_error() {
  local provider=$1
  local key_var=${(U)provider}_API_KEY
  print -u2 "zsh-ai-cmd: $key_var not found. Export it or set ZSH_AI_CMD_API_KEY_COMMAND (\${provider} expands to '$provider'). Get a key at ${_ZSH_AI_CMD_PROVIDER_KEY_URL[$provider]}"
}
