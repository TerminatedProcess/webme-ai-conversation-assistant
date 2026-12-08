# webme: AI conversation assistant

**Live web pages for your AI coding conversation: anything Claude can generate, in your browser, kept up to date while you talk.**

Long chats with an AI agent scroll away, and a terminal is a poor place for a
chart, a diagram or a long explanation. **webme** puts it in your browser
instead. Ask for a running summary of **where the conversation stands right
now**, or for anything else: a chart, an architecture diagram, a timeline, a
report, a comparison table, a checklist, an explainer, a UI mockup, a code
walkthrough. The agent keeps every page current as the conversation moves.
Orange arrows show what just changed.

![A webme summary page: alert box, current recommendation, cost table, bar chart, open questions and decision log](docs/screenshot.png)

*An example summary page ([source](examples/webme-home-nas-summary.html)). It's a plain HTML file that refreshes itself every 15 seconds.*

---

## What it does

- **Anything Claude can generate, as a page.** `webme: <request>` turns any
  request into a self-contained page: charts, flow and architecture diagrams,
  timelines, reports, comparisons, checklists, explainers and study guides,
  UI mockups, code walkthroughs, document lists.
- **A running summary of the conversation.** Plain `webme` gives you the
  current recommendation (with the *why*), the key numbers, steps, open
  questions, a dated decision log, sources. It shows what's true *now*: stale
  content is replaced, not appended.
- **➜ Change markers.** Every turn, the agent clears the old arrows and marks
  exactly what it just changed, so you see the update at a glance.
- **More than one page.** Each new purpose gets its own page next to the
  summary. The agent decides on its own whether
  a request adds to an existing page or needs a new one, and tells you which.
- **Pages stay in sync.** When a number changes on the summary, the chart that
  shows it is redrawn in the same turn.
- **The right visual for the job.** Tables for comparisons, inline SVG charts
  for magnitudes, diagrams for systems and sequences, formatted code for
  walkthroughs.
- **Private and offline.** Each page is a single self-contained HTML file on
  your machine. There are no CDNs, no external scripts and no uploads.

## Install

### Claude Code (full experience)

```
/plugin marketplace add TerminatedProcess/webme-ai-conversation-assistant
/plugin install webme@webme-ai-conversation-assistant
```

Or from your shell:

```bash
claude plugin marketplace add TerminatedProcess/webme-ai-conversation-assistant
claude plugin install webme@webme-ai-conversation-assistant
```

This installs the skill **and** a small session-start hook that:
- reopens the project's pages (one window, one tab each) when you start or resume Claude Code, and
- reminds the agent about them after `/clear` or compaction, so it keeps them going.

### Other coding agents (Codex, Cursor, Gemini CLI, …)

The skill is a standard [Agent Skill](https://agentskills.io): a folder with a
`SKILL.md` file. Copy [`skills/webme/`](skills/webme) into your agent's skills
directory. The pages work the same. Without the hook you don't get auto-reopen
or the reminder. You can wire
[`hooks/webme-session-start.sh`](hooks/webme-session-start.sh) into your
agent's own session-start hook if it has one.

## Use it

Just ask. In Claude Code you can also run the command directly: `/webme:webme`
(or `/webme`, if no other command has that name).

| You say | You get |
|---|---|
| `webme` | A living summary of the conversation so far, updated every turn |
| `webme: pie chart of the budget allocation` | A separate chart page. It's redrawn when the numbers change. |
| `webme: list the tax documents for 2022–2024` | A separate document-list page |
| `webme: diagram how the auth flow works` | An architecture / sequence diagram page |
| `webme: explain Rust lifetimes with examples` | An explainer page you can read alongside the chat |
| `webme: mock up the settings screen we discussed` | An HTML/CSS mockup page |
| `webme: release checklist for v2` | A checklist page, ticked off as you go |
| *(later, same chat)* `add 2021 to the tax list` | The existing list page is updated, with arrows on the new rows |
| `webme load` / `webme load cost chart` | Reopens the index and all pages, or just the named one, as tabs in the browser window on this session's desktop |
| `webme: stop opening the cost chart` | Turns its Autoopen off; it stays on the index |
| `webme: delete the cost chart` | Removes it from the index and deletes the file |

**The first time** the skill runs on a machine, it asks whether to use your
**default browser or a specific one**, and remembers the answer. Pages open in
a **new browser window** (several at once share it, one tab each), not in your browser's
existing window wherever that is. On KDE Plasma 6 the window is moved to the desktop of the
Claude session the page belongs to, even when the browser was cold-started or restored its
last session, and focused only if you're on that desktop.

## How it works

### Where pages live

All pages go to **`~/webme/`** (Windows: `%USERPROFILE%\webme`), named
`webme-<topic>-<purpose>.html`. That's outside your repos, so pages never get
committed by accident. Your browser choice is saved in `~/webme/.browser`.

### Open list

Each **project** (the directory you start Claude Code in) keeps an **open
list** in `~/webme/.open/<project-key>.txt`, one page path per line (lines for
files that no longer exist are dropped on startup). The agent keeps every page
on it in sync. Pages with **Autoopen** off are also listed in
`<project-key>.noauto.txt` next to it.

### Index page

Each project has an **index** page: one row per page with its purpose, kind
and when it last changed. Click a row to open that page. It refreshes every 15
seconds.

### When pages open

Three rules:

1. A page opens on the **workspace / virtual desktop of the Claude session it
   belongs to** (the one with that session's terminal), even if you're busy on
   another desktop at the time.
2. It opens in your default browser, or the one you chose (`~/webme/.browser`).
3. A page that's **already open there is never opened again**; it just
   refreshes with the new content.

On startup and resume, the hook opens the index and every page with
**Autoopen** on, in one new window. After creating or updating a page, the
agent opens it the same way. Pages already open on that workspace are
skipped. On KDE Plasma, if you're on that desktop and a browser window there
already shows the project's index or one of its pages, new pages open as tabs
in that window rather than a new one. All of this goes through `scripts/show.sh`. Each page carries a tiny
beacon script that tells the local webme server (below) it's open. On KDE
Plasma, `show.sh` also checks that one of the project's pages is in a window
on the session's desktop; elsewhere the beacon alone decides.

**Open All** (top right) opens every page on the list that isn't open on this
desktop yet, as tabs next to the index; `webme load` does the same from chat.

Each row has:
- an **auto** switch (on by default): off = the page stays on the index, one click away, but is never opened for you;
- a **trash** button: click it, then click **Delete?** within 4 seconds, to remove the page from the list and delete its file.

The switch and the button are saved by a tiny local server,
`scripts/webme-server.py` (Python 3 standard library, `127.0.0.1`, port 7317 + your uid % 1000; set
`WEBME_PORT` to change it), which the index builder starts when it isn't
running. It only accepts requests carrying the random token in
`~/webme/.server-token`, which only your local index page knows, and only
deletes `.html` files in `~/webme/` that are on the list. The pages' "I'm open"
reports need no token; all they can do is stop a page being opened twice.
Without Python 3 the index still works; its controls show as offline, and
pages are opened without the "already open" check.

Lists from before 1.3.0 (one per conversation) are merged into the project list
on resume; retired lists from before 1.6.0 come back as pages with Autoopen off.

### Living pages and snapshot pages

| Kind | Example | Updated |
|---|---|---|
| **living** | the conversation summary | every turn that adds a fact, number, decision or question |
| **snapshot** | anything else: a chart, diagram, report, explainer, checklist, mockup, document list | when you ask, or when the data it shows changes |

Each page records its kind and a one-line purpose in `<meta>` tags. That's how
the agent matches later requests to the right page.

### Lifetime

- Pages belong to the **project**, not the conversation: they carry over
  across `/clear`, restarts and new conversations, and the agent keeps
  updating them.
- A page stays until you **delete** it. Nothing expires.

### What a summary page contains

The agent uses the sections that fit the topic, roughly in this order:

| Section | Purpose |
|---|---|
| Header | One line of context and "Last updated" |
| Alert box (orange) | Deadlines, risks, the one thing not to get wrong |
| Current recommendation (green) | The answer as of now, with the *why* |
| Numbers | Comparison tables, totals, scenarios |
| Steps / flow | Ordered actions or a diagram |
| Things to know | Concepts that needed explaining |
| Open questions | Unknowns, most important first |
| Decision log | Dated, append-only |
| Sources | Links and the date each was checked |

## Requirements and platforms

| | Supported |
|---|---|
| **Claude Code**, Linux / macOS | ✔ Full: skill and hook. The hook needs `bash` and `jq`. |
| **Claude Code**, Windows | ✔ With [Git for Windows](https://gitforwindows.org) (Claude Code runs hooks in Git Bash) and `jq` |
| **Other coding agents** that read `SKILL.md` | ✔ Skill only (see above) |
| **Cloud sessions** (e.g. Claude Code on the web) | ✖ The page would be written on the remote machine, where your browser can't open it. The skill says so and keeps the summary in chat. |
| **Chat-only apps** (no local file access) | ✖ |

If `jq` is missing, the hook silently does nothing. The skill still works.

**Optional:** with the [Claude in Chrome](https://claude.com/chrome) extension,
Claude can screenshot and check its own pages after big layout changes.

## Privacy

Pages often hold personal details: finances, health, legal matters. The skill
tells the agent to **keep them local**: never upload, publish or share them.
Each page is a self-contained file with no network requests.

## Repository layout

```
.claude-plugin/
  plugin.json            # Claude Code plugin manifest
  marketplace.json       # lets this repo act as its own plugin marketplace
skills/webme/
  SKILL.md               # the skill: the instructions the agent follows
  scripts/show.sh        # opens pages not already open on this workspace (the one entry point)
  scripts/open-page.sh   # opens pages in one new window, or the project's window (Linux, macOS, Windows)
  scripts/make-index.sh  # builds the index page (Autoopen switch + Delete per page)
  scripts/webme-server.py # localhost server: index controls + which pages are open
hooks/
  hooks.json             # registers the session-start hook (Claude Code)
  webme-session-start.sh # cleanup on startup/clear; reopen + remind on resume/compact
examples/                # a sample page
docs/screenshot.png
```

## Changelog

See [CHANGELOG.md](CHANGELOG.md) for what changed in each version, including bug fixes.

## Contributing

Issues and pull requests are welcome. If you change page behavior, describe it
in `skills/webme/SKILL.md`: that file *is* the product.

## License

[MIT](LICENSE)
