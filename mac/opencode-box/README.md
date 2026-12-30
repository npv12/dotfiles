# opencode-box

Hardened persistent OrbStack sandbox for OpenCode v2 (`opencode serve` + default-deny Squid/nginx egress proxy + on-demand isolated Chromium sidecar).

## Key properties

- **Proton Pass only (0 secret files on host disk)**: API keys (`EXA_API_KEY`, `BREVO_API_KEY`, `FIREWORKS_API_KEY`, `GH_TOKEN`, Grafana/OpenSearch) and `OPENCODE_PASSWORD` are resolved in-memory from Proton Pass at container start/connect time and injected strictly into `opencode-egress-proxy` (and `OPENCODE_PASSWORD` into `opencode-workspace`).
- **Tokenless GitHub (`git` + `gh`)**: `GH_TOKEN` lives only in `opencode-egress-proxy`. Inside `opencode-workspace`, both `git` (`http.curloptResolve`) and `gh` (`GH_HOST=github.localhost`) route through the proxy's `github.localhost` broker with zero GitHub credentials in the workspace env or disk.
- **Default-deny egress + anti-rDNS IP-literal block**: Only HTTPS CONNECT `:443` to allowlisted domains; IP literals and private/CGNAT ranges are denied before `dstdomain` matching.
- **Native TUI + Mobile over NordVPN Meshnet**: `oc` and `opencode` attach your native macOS TUI to `opencode-box` by default (`oc --host` / `opencode --host` runs native host OpenCode). Run `opencode-box remote start` to expose `:4096` strictly on your NordVPN Meshnet IP (with `Host` + `Origin` checks and `OPENCODE_PASSWORD` auth).
- **On-demand isolated browser**: `opencode-box browser open` starts a zero-mount Chromium sidecar reachable via Playwright MCP (`codemode: true`) and loopback noVNC (`http://127.0.0.1:6080`); `opencode-box browser stop` drops it to `0 MiB` RAM.

## Fresh-machine bootstrap (dotfiles + Proton Pass only)

Assuming Homebrew is installed and OrbStack is running:

```bash
# 1. Clone dotfiles and run Mac setup (installs brew deps, links ~/.config/opencode, installs launchers)
git clone https://github.com/npv12/dotfiles.git ~/dotfiles
~/dotfiles/scripts/setup.sh

# 2. Authenticate Proton Pass CLI (or store PAT in Keychain as `proton-pass-pat`)
pass-cli login

# 3. Optional: restore your memory repo before first start
git clone git@github.com:npv12/agent-memory.git ~/.config/opencode/memory

# 4. Sync mounts/egress from Proton Pass (`Development/opencode-box-config`), build, start, and verify
opencode-box provision
opencode-box verify

# 5. Sign in to model providers inside opencode-box (or import existing host auth)
opencode-box auth-import
# (or run `oc` and use `/connect` + `/mcp`)
```

Missing mount paths listed in Proton Pass `[mounts]` are skipped automatically until you clone them; once cloned, run `opencode-box sync && opencode-box start` to mount them with read-only `.git/{hooks,config}` overlays.
