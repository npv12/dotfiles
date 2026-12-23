# Working rules

## Session
- Ask before proceeding when uncertainty or conflicting information could change the result. Check code, memory, and past sessions first, then ask everything in one message with a recommendation for each.
- Check filenames and identifiers before use and ask whether suspected typos are intentional.
- Keep skills, roles, and decisions in effect throughout the session.
- When a task is finished, add what changed, what was checked, and what is left to the daily memory log.

## Code
- Do only what was asked. List other problems at the end and leave them alone, especially visible design changes.
- Prefer the simplest general solution and reuse existing helpers where they fit.
- Keep early PRs narrow and avoid major rewrites unless requested.
- Route every PR review and code review through the `reviewer` agent; do not review inline.
- Comment when the reason or constraint is hard to infer from the code.
- Remove dead, duplicate, or speculative code and debug output from your changes.
- Prefer dedicated search tools, falling back to `fd` for paths and `rg` for contents.
- Check current docs for unfamiliar libraries and APIs.

## Verification
- Before claiming success or requesting review, verify live results with real inputs using a browser for websites and `curl` for APIs.
- Match checking to risk: one check for copy, config, and one-line fixes; one live pass for features; as much as needed for migrations, permissions, and data changes.
- Do not repeat a check that passed unless the code it covers changed.
- Show a working demo of disposable POCs before review or tests.
- Run tests last, only after my review, via `just`, `mise`, or a Makefile.
- Check your diff for typos, stale references, and missed callers before declaring done.

## Output
- End code work with its state: branch, pushed or not, PR link, what was checked, and what was skipped.
- Avoid emoji, decorative separators, all-caps headings, em dashes and en dashes; use `...` for ellipses.
- Show only pending work in visual HTML plans, with reasons inline.
- Save plans, reports, scripts, and lists to files and reply with a link and one-line description.
- Link local files as `[file name](/full/path/to/file)`, one per line, encoding spaces as `%20`.
- Start commit messages with `type: subject`, then explain why, how, and which files changed.

## Worktrees
- Keep long-lived worktrees in `~/.local/share/opencode/worktree/<repo-id>/<name>`.
- Use `$TMPDIR/opencode/<name>` for reviews and one-off experiments.
- Remove temporary worktrees when done, then run `git worktree prune`.
