# Specialist lenses

Conditional checklists for the `code-review` skill. Apply a lens only when its
trigger is in the diff. Distilled paraphrase, not copied text: security, data
migration, API contract, and state-machine lenses from garrytan/gstack
`review/specialists/*` (MIT, Garry Tan).

## Security

Trigger: auth, session, tenant scope, secrets, crypto, files, URLs, or untrusted
input touched.

- Gate first: flag only concrete harm (public exposure, unauthorized access or
  third-party send, credential leak, injection/SSRF/XSS, data loss, spend abuse,
  availability loss). A policy worry with no named harm is not a finding.
- Auth boundary: allow-by-default instead of deny-by-default; new endpoint
  missing auth middleware or gate; token/API-key checks that skip expiration;
  role escalation (user editing own role or permissions); session fixation or
  reuse after login.
- Object access per path: list, detail, and file/download usually resolve the
  object through different code, so check tenant/ownership on each separately.
  Ownership recorded at creation must be rechecked against the current role on
  every read, so it does not survive a role downgrade.
- Leaks past a correct guard: the shared error renderer (403/404/500) can return
  internal names, counts, or navigation the blocked role must not see. Read the
  error template and its context builder, not only the guard.
- Identity switch: clearing or rebinding the session before validating the
  callback's single-use state value logs the user out on forced navigation
  (CSRF); check denied, cancelled, and error branches too, where the prior
  session may stay live as the previous identity.
- Trust boundaries: unvalidated input at handlers; query params used directly
  in SQL or file paths; uploads without type/size/content checks; webhooks
  processed without signature verification; command construction in subprocess
  calls; unescaped template, LDAP, or header values; unvalidated outbound URLs
  (SSRF); user paths escaping the intended root (traversal).
- Crypto and secrets: weak hashing (MD5, SHA1) for security use; predictable
  randomness for tokens; non-constant-time comparison of secrets; hardcoded
  keys or IVs; unsalted password hashing; secrets in source, comments, logs,
  error responses, or URLs; plaintext PII where encryption is expected.
- Escape hatches and parsing: raw-HTML rendering of user data
  (`dangerouslySetInnerHTML`, `v-html`, `html_safe`/`raw`, template `|safe`,
  `innerHTML` assignment); untrusted deserialization (pickle, Marshal, unsafe
  YAML) or serialized objects accepted without schema validation.

## Data migration

Trigger: schema change, migration, backfill, or index touched.

- Reversibility: a down migration exists and actually undoes the change (not a
  no-op); rollback without data loss; rollback does not break running code.
- Data loss: dropping populated columns (deprecate first); type changes that
  truncate; dropping tables still referenced by code; renames that miss ORM,
  raw SQL, or views; NOT NULL added over existing NULLs before backfill.
- Lock duration: ALTER or index creation without CONCURRENTLY-style online
  execution on large tables; several ALTERs that could share one lock; schema
  changes taking exclusive locks at peak traffic.
- Backfill: new NOT NULL column without default before its constraint; computed
  defaults needing batch population; no backfill script for existing rows;
  whole-table updates instead of batched ones.
- Indexes: duplicate of an existing index; missing index on a new foreign key;
  partial vs full index choice that misses the real query shape.
- Multi-phase safety: deploy order between code and schema under mixed old/new
  code (rolling deploy); a step that assumes a deploy boundary and crashes the
  old code on the new schema; a flag to handle the mixed-version window.

## API contract

Trigger: endpoint, request/response shape, or webhook schema touched.

- Breaking changes: removed response fields; changed field types; new required
  parameters on existing endpoints; changed method or status codes; renamed
  paths without an alias; public becoming authenticated without a version bump.
- Versioning: mixed strategies (URL vs header vs query) in one API; version
  logic scattered across handlers; deprecated endpoints with no sunset or
  migration path.
- Errors: new endpoints returning a different error format; missing standard
  fields (code, message, details); status codes that do not match the error
  kind; error bodies leaking stack traces or SQL.
- Limits and paging: rate limiting missing where sibling endpoints have it;
  pagination scheme changes (offset to cursor) breaking existing clients;
  changed page sizes or defaults undocumented; paginated responses missing
  total count or next-page indicators.
- Compatibility and drift: clients that cannot force-update; webhook
  subscribers not notified of schema changes; SDKs needing changes; OpenAPI
  spec, README, and examples still describing the old behavior.

## State machines

Trigger: a record with a kind (type, enum, tag) in a pending status that an
owner action settles: proposals, holds, approvals, moderation/review queues,
invitations.

Build the matrix before judging coverage:

1. Find the machine in the code after the diff, not only the hunks.
2. List every kind the settle path handles after the diff, including kinds the
   diff did not add when it changed the shared path. A case falling through to
   a sibling is its own kind.
3. List every owner action that settles a pending record: accept/approve,
   drop/reject, expire, withdraw, release, hold, and others.
4. Write the resulting row for each kind x action from the kind's meaning, as
   the owner expects it, not from what the code does. Deactivate keeps the
   record with its flag off; same-claim replace keeps it; only remove deletes;
   a drop leaves the target untouched.
5. Map each cell to a test exercising exactly that kind and action and
   asserting the resulting row, cited as `path:line` in this checkout. A
   sibling kind's test, a status-only assertion, or a mocked store does not
   cover the cell. Never invent a test path.

Findings:

- Untested cell: one finding per uncovered cell, expected row named, fix is a
  test that settles that kind and asserts that row.
- Wrong row: code leaves a different row than step 4 (for example deactivate
  deleting). Name the line taking the wrong path.
- Collapsed kinds: one branch sending several kinds down one destructive path
  is a finding even when a test covers one kind. Kinds sharing a branch look
  covered when one of them is; that is how a passing gate deletes user data.

Never shrink the matrix to make cells pass, and never mark a cell covered
because a sibling kind's test passes through the same function.
