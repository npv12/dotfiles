#!/usr/bin/env python3
"""Read-only helpers for the dream memory-consolidation workflow.

    sessions.py sessions --from 2026-10-29 --to 2026-11-05
    sessions.py coverage --from 2026-10-29 --to 2026-11-05
    sessions.py missed --from 2026-10-29 --to 2026-11-05
    sessions.py dump <session-id> [--user-chars 260] [--assistant-chars 400]

Dates are inclusive and interpreted in local time.
"""

import argparse
import datetime as dt
import json
import os
import re
import sqlite3
import sys

DB = os.path.expanduser("~/.local/share/opencode/opencode.db")
MEMORY = os.path.expanduser("~/.config/opencode/memory")


def connect():
    uri = f"file:{DB}?mode=ro"
    con = sqlite3.connect(uri, uri=True, timeout=10)
    con.text_factory = lambda b: b.decode("utf-8", "replace")
    return con


def epoch_ms(date_str, end_of_day=False):
    d = dt.datetime.strptime(date_str, "%Y-%m-%d")
    if end_of_day:
        d = d + dt.timedelta(days=1) - dt.timedelta(milliseconds=1)
    return int(d.timestamp() * 1000)


def local_date(ms):
    return dt.datetime.fromtimestamp(ms / 1000).strftime("%Y-%m-%d")


def cmd_sessions(args):
    con = connect()
    lo, hi = epoch_ms(args.start), epoch_ms(args.end, end_of_day=True)
    rows = con.execute(
        """
        SELECT s.id, s.parent_id, s.agent, s.title, s.time_created,
               json_extract(s.model, '$.id') AS model,
               s.tokens_input, s.tokens_output
        FROM session_v2 s
        WHERE EXISTS (
            SELECT 1 FROM session_message m
            WHERE m.session_id = s.id AND m.time_created >= ? AND m.time_created < ?
        )
        ORDER BY s.time_created ASC
        """,
        (lo, hi + 1),
    ).fetchall()
    roots = [r for r in rows if not r[1]]
    children = [r for r in rows if r[1]]
    print(f"{len(roots)} root sessions, {len(children)} child sessions, {args.start}..{args.end}")
    print("date       | agent   | model                | out_tok | title")
    for sid, _parent, agent, title, created, model, _ti, to in roots:
        print(f"{local_date(created)} | {agent or '-':7} | {(model or '-')[:20]:20} | {to or 0:7} | {(title or '')[:60]}")
        print(f"           | sid: {sid}")


def cmd_coverage(args):
    con = connect()
    lo, hi = epoch_ms(args.start), epoch_ms(args.end, end_of_day=True)
    rows = con.execute(
        """
        SELECT s.time_created FROM session_v2 s
        WHERE EXISTS (
            SELECT 1 FROM session_message m
            WHERE m.session_id = s.id AND m.time_created >= ? AND m.time_created < ?
        )
        """,
        (lo, hi + 1),
    ).fetchall()
    counts = {}
    for (created,) in rows:
        counts[local_date(created)] = counts.get(local_date(created), 0) + 1
    day = dt.datetime.strptime(args.start, "%Y-%m-%d")
    end = dt.datetime.strptime(args.end, "%Y-%m-%d")
    print("date       | sessions | daily log")
    while day <= end:
        key = day.strftime("%Y-%m-%d")
        path = os.path.join(MEMORY, "daily", f"{key}.md")
        state = "ok" if os.path.exists(path) else ("missing" if counts.get(key) else "-")
        print(f"{key} | {counts.get(key, 0):8} | {state}")
        day += dt.timedelta(days=1)


def message_parts(con, message_id, data):
    """Message parts. Newer OpenCode stores them in session_part, older sessions keep them inline."""
    rows = con.execute("SELECT data FROM session_part WHERE message_id=? ORDER BY ordinal", (message_id,)).fetchall()
    return [json.loads(row) for (row,) in rows] or json.loads(data).get("content") or []


def wrote_memory(con, session_id):
    for mid, data in con.execute(
        "SELECT id, data FROM session_message WHERE session_id=? AND type='assistant'", (session_id,)
    ):
        for part in message_parts(con, mid, data):
            args = (part.get("state") or {}).get("input")
            if part.get("type") != "tool" or not isinstance(args, dict):
                continue
            if part["name"] == "memory" and args.get("action") in ("write", "edit"):
                return True
            if part["name"] in ("write", "edit") and "opencode/memory/" in str(args.get("path") or args.get("filePath")):
                return True
    return False


def cmd_missed(args):
    """Root sessions that never wrote to memory, skipping those with fewer than 3 user turns."""
    con = connect()
    rows = con.execute(
        """
        SELECT s.id, s.title, s.directory, s.time_created,
               (SELECT COUNT(*) FROM session_message m WHERE m.session_id = s.id AND m.type = 'user') AS turns
        FROM session_v2 s
        WHERE s.parent_id IS NULL AND s.time_created >= ? AND s.time_created <= ?
        ORDER BY s.time_created
        """,
        (epoch_ms(args.start), epoch_ms(args.end, end_of_day=True)),
    ).fetchall()
    missed = [r for r in rows if r[4] >= 3 and not wrote_memory(con, r[0])]
    print(f"{len(missed)} of {len(rows)} root sessions have 3+ user turns and no memory write")
    for sid, title, directory, created, turns in missed:
        print(f"{local_date(created)} | {sid} | {turns:3} | {os.path.basename(directory)} | {title or ''}")


SECRET = re.compile(
    r"\b(?:sk|fw|pk|rk|ghp|gho|ghs|github_pat|glpat|xox[abprs]|lin_api|npm|phc|phx|AKIA|ASIA|AIza)[-_]?[A-Za-z0-9_-]{14,}"
    r"|eyJ[\w-]{8,}\.[\w-]+\.[\w-]+"
    r"|(?i:\b(?:bearer|basic)\s+)[\w.+/=-]{12,}"
    r"|(?i:(?:password|passwd|secret|token|api[_-]?key)[\"']?\s*[:=]\s*[\"']?)[^\s\"',}]{8,}"
)


def clean(text, limit):
    text = SECRET.sub("[secret]", " ".join(text.split()))
    return text[:limit] + ("..." if len(text) > limit else "")


def command_template(text):
    return len(text) > 500 and (text.startswith("#") or "##" in text)


def cmd_dump(args):
    con = connect()
    meta = con.execute(
        "SELECT datetime(time_created/1000,'unixepoch','localtime'), title FROM session_v2 WHERE id=?",
        (args.session_id,),
    ).fetchone()
    if not meta:
        sys.exit(f"unknown session: {args.session_id}")
    print(f"=== {args.session_id} | {meta[0]} | {meta[1] or ''}")
    for mid, kind, data in con.execute(
        "SELECT id, type, data FROM session_message WHERE session_id=? AND type IN ('user','assistant') ORDER BY seq",
        (args.session_id,),
    ).fetchall():
        if kind == "user":
            text = json.loads(data).get("text") or ""
            if text:
                print("USER: " + ("[command-template]" if command_template(text) else clean(text, args.user_chars)))
            continue
        for part in message_parts(con, mid, data):
            # Short lines are progress notes, not findings.
            if part.get("type") == "text" and len(part.get("text") or "") >= 80:
                print("  AI: " + clean(part["text"], args.assistant_chars))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    sub = parser.add_subparsers(dest="command", required=True)

    p = sub.add_parser("sessions")
    p.add_argument("--from", dest="start", required=True)
    p.add_argument("--to", dest="end", required=True)
    p.set_defaults(func=cmd_sessions)

    p = sub.add_parser("coverage")
    p.add_argument("--from", dest="start", required=True)
    p.add_argument("--to", dest="end", required=True)
    p.set_defaults(func=cmd_coverage)

    p = sub.add_parser("missed")
    p.add_argument("--from", dest="start", required=True)
    p.add_argument("--to", dest="end", required=True)
    p.set_defaults(func=cmd_missed)

    p = sub.add_parser("dump")
    p.add_argument("session_id")
    p.add_argument("--user-chars", type=int, default=260)
    p.add_argument("--assistant-chars", type=int, default=400)
    p.set_defaults(func=cmd_dump)

    args = parser.parse_args()
    args.func(args)


if __name__ == "__main__":
    main()
