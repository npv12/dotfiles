# Working rules

## Session
- Ask before proceeding when uncertainty or conflicting information could change the result.
- Check filenames and identifiers before use and ask whether suspected typos are intentional.
- Keep skills, roles, and decisions in effect throughout the session.

## Code
- Prefer the simplest general solution and reuse existing helpers where they fit.
- Keep early PRs narrow and avoid major rewrites unless requested.
- Route every PR review and code review through the `reviewer` agent; do not review inline.
- Comment when the reason or constraint is hard to infer from the code.
- Remove dead, duplicate, or speculative code and debug output from your changes.
- Prefer dedicated search tools, falling back to `fd` for paths and `rg` for contents.
- Check current docs for unfamiliar libraries and APIs.

## Verification
- Before claiming success or requesting review, verify live results with real inputs using a browser for websites and `curl` for APIs.
- Show a working demo of disposable POCs before review or tests.
- Run tests last, only after my review, via `just`, `mise`, or a Makefile.
- Check your diff for typos, stale references, and missed callers before declaring done.

## Output
- Show code first, then use up to three lines for what you skipped and when to add it.
- Avoid emoji, decorative separators, all-caps headings, em dashes and en dashes; use `...` for ellipses.
- Show only pending work in visual HTML plans, with reasons inline.
- Save plans, reports, scripts, and lists to files and reply with a link and one-line description.
- Link local files as `[file name](/full/path/to/file)`, one per line, encoding spaces as `%20`.
- Start commit messages with `type: subject`, then explain why, how, and which files changed.

## Worktrees
- Keep long-lived worktrees in `~/.local/share/opencode/worktree/<repo-id>/<name>`.
- Use `$TMPDIR/opencode/<name>` for reviews and one-off experiments.
- Remove temporary worktrees when done, then run `git worktree prune`.
