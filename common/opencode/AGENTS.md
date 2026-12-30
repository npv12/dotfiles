# Working rules

## Session
- Ask before proceeding when ambiguity or conflicts could change the result: check code, memory, and past sessions first, then ask everything in one message with a recommendation per item.
- Check filenames and identifiers before use; ask whether suspected typos are intentional.
- Keep skills, roles, and decisions active throughout the session.
- When a task ends, log what changed, what was checked, and what is left via the `memory` tool (never append memory files via shell).

## Code
- Do only what was asked; list other problems at the end untouched (especially visible UI changes).
- Prefer the simplest general solution, reuse existing helpers, and keep early PRs narrow without major rewrites unless asked.
- Route every PR/code review through one `reviewer` agent by default (two only if asked); do not review inline.
- Comment non-obvious reasons/constraints; remove dead, duplicate, or speculative code and debug output.
- Prefer dedicated search tools (`fd`/`rg` fallback). Check current docs/web for unfamiliar libraries and APIs.

## Verification
- Verify live with real inputs (browser for web, `curl` for APIs) before claiming done or requesting review.
- Match effort to risk: 1 check for copy/config/one-liners, 1 live pass for features, thorough for migrations/permissions/data. Don't repeat passing checks unless covered code changed.
- Demo disposable POCs before review/tests. Run tests last (after user review) via `just`, `mise`, or Makefile.
- Check your diff for typos, stale refs, and missed callers before declaring done.

## Output
- End code work with state: branch, pushed or not, PR link, checked, skipped.
- No emoji, decorative separators, all-caps headings, or em/en dashes; use `...` for ellipses.
- Visual HTML plans: pending work only with inline reasons.
- Save user-facing plans, reports, scripts, and lists to `$OPENCODE_EXCHANGE_DIR` (never container-private `/tmp`); reply with a link and one-liner.
- Link local files as `[file name](/full/path/to/file)`, one per line, `%20` for spaces.
- Commits: `type: subject`, then why, how, and files changed.

## Worktrees
- Long-lived: `~/.local/share/opencode/worktree/<repo-id>/<name>`. Reviews/one-offs: `$TMPDIR/opencode/<name>`. Remove temp worktrees when done + `git worktree prune`.
