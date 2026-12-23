---
name: kitsune
description: "Use before the first Kitsune call, and whenever a task involves browsing, reading a page, filling a form, or the user says to use the browser or names a tab."
---

# Kitsune (Zen fork)

All tools live under `tools.kitsune` inside `execute`. Check each signature with `search` before the first call.

## Entry points

A session lists `browser_open_tab`, `browser_tabs` and `browser_run_python`. `browser_recover` appears once a result needs it.

- `browser_run_python({code, timeout})`: use this for nearly everything (reads, clicks, fills, waits). `browser`, `tab`, `time`, `re` and `json` are preloaded. Do not call `kitsune.connect()`.
  - Image: `result = tab.screenshot(preview=True)`, only when you need to see the page. Text reads are cheaper.
  - Status: `browser.status()` returns `zen.spaces`, and `paused: true` while the user has Kitsune paused.
- `browser_open_tab({url, reason, space})`: open tabs with this, directly, never through `browser_recover` or a script. `reason` is one short line saying why. It returns `tabId`; then use `browser.tab(tabId)` in scripts. If the user turned on ask-on-open, each call asks them in a Kitsune prompt showing the URL, the space and the reason.
- `browser_tabs({action: "request", tab_id, reason})`: asks the user to hand over one of their tabs.
- `browser_recover`: only after a stop, and follow the stop's hint.
  - `action: "resume"` with `call`, `resume_token`: continues a stopped batch, parallel or workflow call.
  - `action: "ask"` with `reason`, `message`, `tab_id`: hands a step to the user (sign-in, CAPTCHA `human_check`, a control that ignores synthetic clicks `trusted_input`, or a choice `other`).
  - `action: "tool"` with `name`, `arguments`: runs one held operation as a direct call, so the user is asked about it. Never replay work that already finished.
- Never put resume or confirm tokens inside a script.

## One call, one observation

- Put every action whose target is already known into one script. Read once at the end and set `result = {...}` with evidence (url, title, counts, extracted rows). Do not narrate.
- Printed output and `result` share 16 KB, and each script gets 100 browser calls. Filter in Python and return only what the next decision needs. In loops, check `browser.calls_left` and `browser.seconds_left`.
- Variables reset between scripts, but tabs persist. Carry tab ids forward in your reply, not in Python state.
- Inspect before you pick an unknown target: run a scoped `snapshot`/`query` first, then act in the next script. Do not guess refs.
- Failed reads and `wait_for` raise `KitsuneError` (`TimedOut` on timeout), which you can catch. A failed write, `needs_user` or policy refusal stops the script even inside `try`. Writes that already ran stay applied.

## Tabs: ids, ownership, spaces

- Ids come from `browser.tabs()`, which returns dicts with `id, url, title, active, owned, index`, plus `hidden`, `space` and `container` in this fork. `browser.tab(id)` takes that id. It is never a list position.
- Tabs in other Zen spaces are listed with `hidden: true, index: null`. They are live and take reads and writes like any other tab. Never treat them as closed.
- Tabs you created (`owned: true`) are writable. User tabs are read-only. Writes to them fail with `user_tab_read_only`, nothing runs, and you get no prompt. Do not retry or work around it. Either ask for the tab with `browser_tabs action=request`, or open your own tab.
- `browser_open_tab({url, reason, space: "Agents"})` files the tab into that Zen space without moving the user's view. Without `space`, the tab opens in the space the user is currently in. Before naming a space, read `browser.status()["zen"]["spaces"]` in a script and use one with `targetable: true`. An untargetable space fails with `space_not_targetable`.
- If the user has a dedicated agent space, put all agent tabs there.
- Never call `tab.show()` unless the user asks. It takes over their view.
- Exception: when testing an app or site, bring your own tabs to the foreground with `tab.show()` so the user can watch the work.

## Before taking over

- Ask the user which tab or space to use, then act only there. If they already have the page open, use that tab (read it, or request it) instead of opening a duplicate.
- Open tabs with `browser_open_tab`. With ask-on-open on, that call asks the user once and the tab is then yours with no more prompts, while `browser.new_tab`, batch `newTab` and new windows fail with `open_tab_tool_required`; do not retry them.
- A rejected `browser_open_tab` is the person choosing not to go there. Ask which tab or space they want instead; do not repeat the call.

## Failures

| code | meaning | do |
|---|---|---|
| `tab_closed` | the tab is gone | stop using the id and tell the user. Do not open a replacement unless asked |
| `tab_unavailable` | the browser did not answer; this does not prove the tab closed | retry once, then re-list `browser.tabs()` and use the id it returns |
| `user_active` | the person is typing or using that tab; nothing ran | wait a few seconds and retry, or move to your own tab |
| `user_tab_read_only` | write to a user tab | ask (`request`) or open your own tab |
| `needs_user` | approval required | follow its hint; a held step runs through `browser_recover` action=tool, which asks the user |
| `open_tab_tool_required` | ask-on-open is on and a script or `browser_tabs new` tried to open a tab | open it with `browser_open_tab`, then pass its `tabId` into the script |
| `paused_by_user` | the user turned on Pause in the Kitsune popup; nothing ran | tell the user and wait; do not retry |

After a browser restart, ids get reused. Re-list before acting on an old id.

## Reading

- `tab.snapshot(text=True)`: the tree plus visible text, with refs (`e12`) to act on. Scope it with `tab.snapshot("main", text=True)` or `max_depth=`. Python uses `max_depth`, not `depth`.
- `tab.query(selector, fields=[...], limit=N)`: rows of `text, href, value, src, alt, id, name` or any attribute. It accepts native CSS only (no `text=`, `:has-text` or refs) and searches only the current document. Each row's `text` is clipped at 400 chars. For a full block, pass `fields=["html"]` and strip the tags in Python. `href` comes back absolute.
- `tab.text()` for prose, `tab.info()` for url/title/readyState, `tab.forms()` for fields, `tab.markdown(target)` for one block whole.
- Refs die when the tab navigates. After a navigation, use selectors or the fresh refs in `r["snapshot"]`.
- If a read warns that the page is still rendering, call `tab.wait_for(content=True)` or `tab.wait_for(text_gone="Loading")`. Do not use `time.sleep`.

## Forms and clicks

- `tab.fill(target, value)` replaces a value. `tab.type(target, text)` appends. `tab.click(target)`, `tab.press("Enter", target)`, `tab.select_option(target, value, by_text=False)`, `tab.check(target)`.
- Targets can be refs, CSS, or `text=`/`role=` selectors. A target that matches several elements raises `ambiguous_target`. Pass `first=True` only if the first match is what you want.
- Actions return `r["snapshot"]` with what changed. Check that before you take another snapshot.
- Verify a submit by reading back `tab.info()["url"]`/`["title"]` or `tab.wait_for(url=...)`. `ok: true` only means the event was dispatched.

## Worked example: Amazon top reviews

Open your tab first with `browser_open_tab({url: "https://www.amazon.com", reason: "Search Amazon for USB-C hub reviews", space: "Agents"})`, then pass its `tabId` into the script:

```python
t = browser.tab(TAB_ID)
t.fill("#twotabsearchtextbox", "usb-c hub"); t.press("Enter", "#twotabsearchtextbox")
t.wait_for(target='[data-component-type="s-search-result"]')
asins = {}
for row in t.query('[data-component-type="s-search-result"] a[href*="/dp/"]', ["href"], limit=60):
    m = re.search(r"/dp/([A-Z0-9]{10})", row["href"])
    if m: asins.setdefault(m.group(1), row["href"])
out = {}
for asin, url in list(asins.items())[:3]:
    t.navigate(url)
    revs = t.query('[data-hook="review"]', ["html"], limit=5)
    out[asin] = [re.sub(r"\s+", " ", re.sub(r"<[^>]+>", " ", r["html"])).strip()[:600] for r in revs]
result = {"tab": t.id, "url": t.info()["url"], "found": len(asins), "reviews": out}
```

For more than a handful of pages, open several tabs (one `browser_open_tab` each) and use `browser.parallel([[{"action": "navigate", "url": u, "tabId": t.id}, {"action": "text", "tabId": t.id}], ...])`, with one sequence per tab.

## Do not

- Do not use `tab.evaluate`, `browser_evaluate` or a `js=` wait. The signed extension build refuses page JavaScript. Use `query`, `snapshot` and `markdown`.
- Do not open a new tab when the user already has the page open, or as a replacement for a closed or refused tab, unless they ask.
- Do not say a page changed, a form submitted or an item was added until you read it back.
- Do not dump whole pages, snapshots or raw HTML into the reply. Extract what was asked and cite url and counts.
- Do not pass list indices to `browser.tab()`, guess refs, or reuse refs after navigation.
