---
name: webme
description: Maintain live, auto-refreshing local web pages for the conversation, holding anything Claude can generate — a running summary (state, recommendations, numbers, deadlines, open questions, decisions) updated every turn, and pages of any other kind on request: charts, diagrams, flowcharts, timelines, reports, comparison tables, checklists, explainers, study guides, document lists, UI mockups, code walkthroughs. Orange arrows mark what changed. Several pages per project; Claude decides whether a request adds to an existing page or starts a new one. Not for cloud (web) sessions. Use ONLY when the user explicitly asks — "webme", "/webme", "webme: <anything>", "make a web page of this", "keep a running summary page". Never start one unprompted.
---

# webme — living pages for the conversation

Long chats scroll away. A webme page is the user's **stable reference**: what
is true *now*, not a transcript. Keep chat replies short and let pages carry
the detail. A conversation can have **several pages**, one per purpose.

**A page can hold anything you can generate.** The running summary is the
default (`webme` alone), but `webme: <request>` can ask for any content that
reads better in a browser than in a terminal: a chart, an architecture or
flow diagram, a timeline, a report, a comparison table, a checklist, an
explainer or study guide, a UI mockup, a code walkthrough, a document list.
Build exactly what was asked, as a well-designed page, and keep it current.

## Where it runs

Global skill for Claude Code on any machine: Linux, macOS, Windows (desktop
app or CLI; its shell is Git Bash, so `~` and bash work there too).

**Cloud sessions (Claude Code on the web) can't use it.** The page would be
written on the remote machine, where the user's browser can't open it, and
publishing it somewhere breaks the "stays local" rule. In a cloud session
(no local desktop, e.g. `CLAUDE_CODE_REMOTE` is set), say so in one line and
keep the summary in chat instead.

## Where pages live

All pages go in **`~/webme/`** (Windows: `%USERPROFILE%\webme`), one folder for
every project, named `webme-<topic>-<purpose>.html`, a short kebab slug (e.g.
`webme-hostlore-ui.html`, `webme-taxes-allocation-pie.html`). It's outside
every repo, so pages never get committed. **Pages never expire.** A page
stays until the user deletes it (index trash button, or asks you); see
"The open list".

## Each request: add to a page, or start a new one?

**Pages belong to the project, not the conversation.** Users `/clear` often
while staying on the same work, so pages on the project's open list carry
over across `/clear` and new conversations: keep them and continue them.

Decide yourself; don't ask. Match the request against the **purpose** of each
page on the open list, not just its topic:
- **Same purpose → add to that page.** More facts for a running summary, one
  more slice on an existing chart, more years on an existing document list.
- **Different purpose → new page**, even if the topic is the same. "Summarize
  our conversation", "pie chart of the allocation", "pull up my tax
  documents for 2022–2024" and "explain how capital-gains brackets work" are
  four pages, even if they're all about taxes.
- **A different topic → always a new page.**
- **Say what you chose in one line** ("new page: `webme-tax-docs.html`" or
  "added to `webme-hostlore-ui.html`"). The user redirects if it's wrong.

## First run of the skill: default browser or a specific one?

The choice is saved per machine in **`~/webme/.browser`** (one line: `default`,
or the command for a specific browser). If that file is missing, this is the
first run: before opening anything, ask with AskUserQuestion:
- **Default browser**: whatever the OS opens HTML files with.
- **A specific browser**: then ask which one, find its command or path, and
  save that.

If you know a browser on this machine has the Claude extension, say so in
that option's description: only that browser lets Claude screenshot and
check the page. After the first run, never ask again; read the file. The
user changes it by saying so, and then you rewrite the file. The resume hook
reads the same file.

### Opening pages: three rules

1. A page opens on **this Claude session's workspace / virtual desktop**: the
   one holding the session's terminal window. The user may be busy in another
   session on another desktop; don't pull pages into that.
2. It opens in the default or designated browser (`~/webme/.browser`).
3. **Never open a copy of a page that's already open** there. An open page
   reloads itself every 15 s, so updating the file is enough.

`scripts/show.sh` applies all three. It's the **only** way to open pages:
run it after you **create or update** a page, passing the pages you touched
(`$f` = the project's open list, below):

```bash
bash <this skill's folder>/scripts/show.sh "$f" <page.html> [<page.html> ...]
```

It rebuilds the index, then opens, in **one new window**, only the pages that
aren't already open on the session's workspace. It prints what it opened
(nothing = they were already open). Pages with Autoopen off are never opened
by it. How it knows a page is open: `make-index.sh` adds a small beacon
script (`id="webme-beacon"`) to every page on the list, which reports the
page to the local webme server on every load. So **keep that script if you
rewrite a page** (if you drop it, `show.sh` adds it back). On KDE Plasma it
also checks that a window on the session's desktop shows one of the project's
pages; elsewhere the beacon alone decides.

`show.sh` uses `scripts/open-page.sh` to open windows: one new window (so it
lands on a desktop of its own, not in the browser's existing window), several
pages as tabs of it, on Linux, macOS and Windows (Git Bash). On KDE Plasma 6
it also moves the window to the session's desktop (found from the terminal
window of the Claude process, `scripts/kde-lib.sh`), and focuses it only if
the user is on that desktop. Exception on KDE: if the user is on the session's
desktop and a window of the browser there already shows the project's index
or one of its pages, the new pages open as tabs in that window instead. Don't
call `open-page.sh` yourself.

### `webme load`: reopen pages on request

`webme load` (or `/webme load <page>`) means the user lost a page (closed the
tab, or it's on another desktop) and wants it back **here**. Match the words
after `load` to pages on the open list (title, slug or purpose; several are
fine); no words = the index plus every page on the list:

```bash
bash <this skill's folder>/scripts/show.sh --load "$f" <page.html> [...]   # named pages
bash <this skill's folder>/scripts/show.sh --load --all "$f" "$index"      # no words: index + all pages
```

`--load` opens named pages even with Autoopen off or when they look open
already, and on KDE puts them as tabs in **any** window of the designated
browser on the session's desktop (not only one already showing this project);
with none there, a new window moved to that desktop. `--all` opens every page
on the list not already open there. The index's **Open All** button runs the
same `--load --all`. Say in one line what was opened.

Never kill a running browser to open a page. A tab the user opened is outside
Claude's tab group, so Claude can't see or switch to it.

## Start a page

1. **File:** `~/webme/webme-<slug>.html` (above), unless the user names a
   path. Never reuse a name that exists for a different purpose.
2. **`<head>` must have:**
   - `<meta name="webme" content="active">`: the hooks find pages by it.
   - `<meta name="webme-purpose" content="<one line: what this page is for>">`.
   - `<meta name="webme-kind" content="living">` or `"snapshot"`:
     - **living:** a running summary, updated every turn (below).
     - **snapshot:** any other generated page (a chart, diagram, report,
       explainer, checklist, mockup, document list, …).
       Update it when the user asks, or when the data it shows changes
       anywhere in the conversation (see "Keep every page in sync").
   - `<meta http-equiv="refresh" content="15">`.
3. **Build it from the whole conversation so far** (living), or from the
   data the request names (snapshot).
4. **Add it to the open list** (next section).
5. **Show it:** `bash <this skill's folder>/scripts/show.sh "$f" <page>`. Do
   this after every update too; it opens nothing when the page is already
   open on the user's workspace.

## The open list: which pages are live

Each **project** has an **open list**: one absolute page path per line. It
decides which pages the hook reopens and which pages you keep in sync. The
project is the directory Claude Code was started in (your working directory
at session start, not a later `cd`). Its list file is
`~/webme/.open/<key>.txt`, key = that directory with every character outside
`A-Za-z0-9._-` turned into `_`. The hook's reminder gives the exact path;
otherwise compute it (run from the start directory):

```bash
f=~/webme/.open/$(printf %s "$PWD" | tr -c 'A-Za-z0-9._-' _).txt   # printf, not pwd: its newline would become a trailing _
```

Next to it, **`${f%.txt}.noauto.txt`** lists the pages whose **Autoopen** is
off, the same way. Every page on the open list is live (keep it in sync);
Autoopen only decides whether `show.sh` opens it (at session start, or after an update).

**Index page.** `~/webme/.index/<key>.html` shows every page of the project,
one row each; clicking a row opens that page. It opens nothing by itself.
Each row has an **auto** switch and a
**Delete** button (two clicks); both are saved by `scripts/webme-server.py`, a
localhost action server the index builder starts. The user may toggle or
delete pages there between turns: trust the list files, not your memory of
them. **After every change to either list, rebuild it** (it prints its path;
`show.sh` does this for you):

```bash
bash <this skill's folder>/scripts/make-index.sh "$f"
```

- **Creating a page:** append its absolute path (no duplicates; create the
  dir/file if missing):
  ```bash
  p=/abs/path/webme-x.html; mkdir -p "${f%/*}"; grep -qxF "$p" "$f" 2>/dev/null || echo "$p" >> "$f"
  ```
- **Renaming a page:** after `mv`, replace its line:
  ```bash
  sed -i.bak "s|^$old\$|$new|" "$f" && rm -f "$f.bak"   # $old, $new = absolute paths
  ```
(`$f` = the list path, above.)

- **Autoopen off** ("retire / close / stop opening / stop showing that
  page", "I read it"): add it to the noauto list. It stays on the index.
  ```bash
  p=/abs/path/webme-x.html; n=${f%.txt}.noauto.txt; grep -qxF "$p" "$n" 2>/dev/null || echo "$p" >> "$n"
  ```
- **Autoopen on** ("bring back …"): remove its line from the noauto list.
- **Delete** ("delete / remove that page"): **only when the user explicitly
  asks.** Remove its line from both lists, then delete the file.
  ```bash
  p=/abs/path/webme-x.html; for l in "$f" "${f%.txt}.noauto.txt"; do [ -f "$l" ] && { grep -vxF "$p" "$l" > "$l.tmp"; mv "$l.tmp" "$l"; }; done; rm "$p"
  ```
- Rebuild the index after each of these.

## Checking a page yourself (screenshot)

Only possible in a browser with the Claude in Chrome extension. Its
`navigate` refuses `file://` URLs, even with "Allow access to file URLs" on.
To look at a page, serve its folder on localhost only for the check, then
stop the server:

```bash
python3 -m http.server 8765 --bind 127.0.0.1 --directory ~/webme >/dev/null 2>&1 &
# navigate a new Claude tab to http://127.0.0.1:8765/<file> → screenshot → close that tab
kill %1    # stop the server (or kill its PID)
```

Do this after big layout changes (new charts or diagrams), not every turn.

## Lifetime

webme pages live as long as they're on the project's open list: across
`/clear`, restarts and new conversations, until the user deletes them.

The session-start hook (`hooks/webme-session-start.sh`, installed with the
Claude Code plugin; other agents can run it from their own session-start
hook, or go without it):
- **startup / resume:** runs `show.sh`, which opens the project's index and
  its Autoopen pages (living and snapshot) in one new window, skipping any
  already open on the session's workspace. Then it injects
  "webme is ACTIVE, pages: …" plus the open-list path.
- **clear / compact:** injects the same reminder only; the pages are still open.
- Lines whose files no longer exist are dropped from the list. Nothing is
  deleted or expired. A pre-1.3.0 per-conversation list is merged into the
  project list on resume.

So when you see that reminder, keep updating those pages and don't reopen
them. No memory file is needed.

## Every turn while active

**Keep every page on the open list in sync.** Each turn, check all of
them, not just the one the request was about. If a fact, number or decision
changes and another page shows it or is built from it, update that page in
the same turn too. Example: the summary page records a new allocation figure,
so the allocation pie chart is redrawn with it. A snapshot page is exempt
only from the "every turn" summary updates; it still changes whenever its
own data changes.

- **Update the page in the same turn** as any new fact, decision, number or
  question. Bump "Last updated" (date, and time if it helps).
- **Change markers:** first remove every `chg` class left from the previous
  update, then add `class="chg"` to each heading, row, list item or box you
  changed. An orange ➜ arrow appears beside each one. **No legend**; the
  user knows what the arrows mean.
- **Replace stale content in place.** The page shows what's true *now*.
  Only the decision log grows; old entries stay.
- Answered questions leave "Open questions". Their answers go into the
  body and the decision log.
- In chat, say which pages were updated and name the sections that changed. Don't
  repeat the content.
- If a turn adds nothing new, leave the page alone.

## Page shape

Self-contained HTML in a single file: inline CSS and SVG (a small inline
`<script>` is fine when the content needs it, e.g. sorting a table), no CDNs,
no external scripts or fonts. That keeps it private and working offline. The
page reloads every 15 s, so don't build anything that needs typed-in state
to survive a reload.

A snapshot page is the content that was asked for, laid out for that
content (a diagram page is mostly the diagram; an explainer reads like a
short article with headings; a checklist has checkboxes), plus a header with
its purpose and, where facts were used, Sources. For a living page, use the sections that fit the
topic, roughly in this order:

| Section | Purpose |
|---|---|
| Header | One line of context (who/what/where) + Last updated |
| **Alert box** (orange) | Deadlines, risks, the one thing not to get wrong |
| **Current recommendation / state** (green) | The answer as of now, with the one-line *why* for each point |
| Numbers | Tables of costs, comparisons, scenarios (typical vs worst case), totals row |
| Steps / flow | Ordered actions with dates, or a diagram |
| Things to know | Key concepts the user needed explained |
| Open questions | Highlighted TBDs; the most important first |
| Decision log | Dated, append-only |
| Sources | Links + date checked |

## Pick the right visual

Use whichever communicates fastest:
- **Table:** options compared side by side; costs.
- **Inline SVG bar chart:** comparing magnitudes (premiums, totals). If a
  `dataviz` skill is installed, load it first for colors and marks.
- **Flow chart / timeline (inline SVG, or styled HTML boxes with arrows):**
  sequences, deadlines, "if X then Y" logic.
- **Highlighting:** `<mark>` or colored spans for the critical numbers or
  words. Never use color alone; pair it with a symbol or text (✔ ✖ ⚠).
- **Diagrams (inline SVG):** architecture, data flow, state machines,
  sequence diagrams, org/dependency trees. Draw them yourself; no diagram
  libraries from a CDN.
- **Code:** `<pre><code>` blocks with light inline-CSS highlighting for
  walkthroughs and before/after diffs.
- **Mockups:** plain HTML/CSS approximating the proposed UI.
- **Image:** embed a local image by relative path when the user provided one
  or it really helps.
- Plain short bullets when nothing else fits. Text the user can skim, not essays.

## Style

- Readable: ~18px body, max-width ~960px, high contrast, light background.
- Fixed classes: `.alert` (orange), `.rec` (green), `.tbd` (orange bold for
  unknowns), `.muted`, `.num` (right-aligned numbers), `tr.total`, and
  `.chg:not(tr)::before, tr.chg > :first-child::before { content: "➜ "; color: #e67700; font-weight: bold; font-size: 1.3em; }`
  (a pseudo-element on the `tr` itself would add a cell and shift the row).
- No sound, autoplay or animation.

## Guardrails

- The page stays **local**. Never upload, publish or share it. It often holds
  personal health, financial or legal details.
- Uncertain or stale figures carry a `.tbd` marker and say where they came
  from. Facts verified online carry the check date in Sources.
- A summary page mirrors the conversation. Don't put recommendations on it
  that weren't made in chat. A generated page (explainer, report, diagram)
  holds new content by design; still flag in chat anything on it the user
  should act on.
