---
name: kitsune
description: Drive the user's Zen browser through the Kitsune MCP server (Zen fork) from Code Mode. Load before the first kitsune call whenever the task involves browsing, reading a page, filling a form, clicking through a site, scraping listings, extracting reviews (Amazon or any other site), or the user says "use my browser", "open this in my browser" or names a tab or Zen space. Covers the browser_run_python Python API, tab ids and ownership, Zen spaces, failure codes and what not to do.
---

# Kitsune (Zen fork)

All tools live under `tools.kitsune` inside `execute`. Check each signature with `search` before the first call.

## Entry points

- `browser_run_python({code, timeout})`: use this for nearly everything (reads, clicks, fills, waits, new tabs). `browser`, `tab`, `time`, `re` and `json` are preloaded. Do not call `kitsune.connect()`.
- `browser_tools_call({name, arguments})`: use it to recover one operation after a script stops for `needs_user`, or call it with `name` alone to inspect a direct tool's schema. Do not use it for the normal browsing loop, and never replay work that already finished.
- `browser_ask_user({reason, message, tab_id})`: for sign-in, CAPTCHA (`human_check`), a control that ignores synthetic clicks (`trusted_input`), or a choice (`other`).
- `browser_resume({call, resume_token})`: continues a stopped batch, parallel or workflow call. Never put resume or confirm tokens inside a script.
- `browser_take_screenshot`: only when you need an image. Text reads are cheaper.
- `browser_tabs({action: "request", tab_id, reason})`: asks the user to hand over a tab.
- `browser_status` and every other registry tool are not direct entries here: call `browser_tools_call({name: "browser_status", arguments: {}})`. It reports `zen.spaces`.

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
- `browser.new_tab(url, space="Agents")` files the tab into that Zen space without moving the user's view. Without `space`, the tab opens in the space the user is currently in. Before naming a space, read `zen.spaces` through `browser_tools_call({name: "browser_status"})` and use one with `targetable: true`. An untargetable space fails with `space_not_targetable`.
- If the user has a dedicated agent space, put all agent tabs there.
- Never call `tab.show()` or `browser_tabs action=select` unless the user asks. Both take over their view.

## Before taking over

- Ask the user which tab or space to use, then act only there. If they already have the page open, use that tab (read it, or request it) instead of opening a duplicate.
- Ask-before-act holds writes until the user approves them, and with `askNavigation` it also holds every
  navigate, new tab and new window. The prompt names the URL and the tab. Wait for approval, then run only
  the remaining work; do not route around the hold.
- A declined hold (`decision: "declined"`) is the person choosing not to go there. Ask which tab or space
  they want instead; do not repeat the call. `browser_resume(call, resume_token)` asks them again, so use it
  only when they ask you to.

## Failures

| code | meaning | do |
|---|---|---|
| `tab_closed` | the tab is gone | stop using the id and tell the user. Do not open a replacement unless asked |
| `tab_unavailable` | the browser did not answer; this does not prove the tab closed | retry once, then re-list `browser.tabs()` and use the id it returns |
| `user_active` | the person is typing or using that tab; nothing ran | wait a few seconds and retry, or move to your own tab |
| `user_tab_read_only` | write to a user tab | ask (`request`) or open your own tab |
| `needs_user` | approval required | ask the user, then `browser_tools_call` that one op |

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

Run this in your own tab, in the space the user named:

```python
t = browser.new_tab("https://www.amazon.com", space="Agents")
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

For more than a handful of pages, open several tabs and use `browser.parallel([[{"action": "navigate", "url": u, "tabId": t.id}, {"action": "text", "tabId": t.id}], ...])`, with one sequence per tab.

## Do not

- Do not use `tab.evaluate`, `browser_evaluate` or a `js=` wait. The signed extension build refuses page JavaScript. Use `query`, `snapshot` and `markdown`.
- Do not open a new tab when the user already has the page open, or as a replacement for a closed or refused tab, unless they ask.
- Do not say a page changed, a form submitted or an item was added until you read it back.
- Do not dump whole pages, snapshots or raw HTML into the reply. Extract what was asked and cite url and counts.
- Do not pass list indices to `browser.tab()`, guess refs, or reuse refs after navigation.
