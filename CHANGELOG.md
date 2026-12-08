# Changelog

All notable changes to webme. Versions follow the plugin's `version` in `.claude-plugin/plugin.json`.

## 1.9.0 (2026-12-07)

### Added
- **`webme load [page]`**: reopen lost pages on the session's desktop. Named pages open even
  with Autoopen off or when they look open elsewhere; with no page named, the index and every
  page not already open there. On KDE they open as tabs in any window of the designated browser
  on that desktop (falls back to a new window moved there). New `show.sh --load` / `--all`.
- **Open All** button on the index: opens every page on the list that isn't open on this desktop
  yet (`POST /open-all` on webme-server → `show.sh --load --all`).

## 1.8.0 (2026-12-06)

### Changed
- **New pages join the project's existing window instead of opening another**
  ([#3](https://github.com/TerminatedProcess/webme-ai-conversation-assistant/issues/3)). On KDE
  Plasma, when you're on the Claude session's desktop and a window of the browser there already
  shows the project's index or one of its pages, `open-page.sh` activates that window and opens
  the pages as tabs in it. Otherwise (another desktop on screen, no such window, not KDE, or
  `open-page.sh` run without `show.sh`) it opens one new window as before. Activating a window
  on a desktop you're not looking at would switch you to it, so that case keeps the new window.

### Fixed
- **The index counted as "not open here" for 15 s after a page was added.** Its title ends in
  the page count, which changes as pages are added, while the open tab still shows the old one
  until it reloads. Windows are now matched on the title without the count.
- **A page whose title has `&`, `<`, `>` or quotes was never recognised as open on KDE.** The
  `<title>` source holds `&amp;`, the window caption shows `&`. Titles are now decoded first.

### Internal
- `kde-lib.sh` gains `webme_kwin_query` (run a KWin script and read its tagged `print()` lines
  from the journal; was inline in `show.sh`) and `webme_project_titles`.

## 1.7.1 (2026-12-05)

### Fixed
- **A page opened on whatever desktop you were looking at, not the Claude session's**
  ([#2](https://github.com/TerminatedProcess/webme-ai-conversation-assistant/issues/2)). With
  several sessions on several KDE desktops, a page updated by one session popped up in the
  middle of another session's work. Pages now open on, and are looked for on, the desktop
  holding the owning session's terminal window (found by walking the Claude process's parent
  pids to a window; new `scripts/kde-lib.sh`). The page's window gets focus only if you're on
  that desktop. Outside KDE nothing changes.

## 1.7.0 (2026-12-05)

### Fixed
- **A new page never opened when the index tab was closed** ([#1](https://github.com/TerminatedProcess/webme-ai-conversation-assistant/issues/1)).
  The skill told the agent to "open nothing" when a project had 2+ pages, assuming the index
  was open and would open the page itself.
- **Opening a second index opened every page again.** The index remembered the pages it had
  opened in `sessionStorage`, which is per tab.

### Changed
- Pages now open by three rules: on the **current workspace**, in the **default or chosen
  browser**, and **never as a second copy** of a page already open there.
- New `scripts/show.sh`: the one entry point for opening pages. The agent runs it after
  creating or updating a page, and the session-start hook runs it on startup/resume.
- Every page on a project's list gets a small beacon script (`id="webme-beacon"`, added by
  `make-index.sh` without changing the file's timestamp) that reports the page as open to
  the local webme server. On KDE Plasma, `show.sh` also checks that one of the project's
  pages is in a window on the current desktop.
- The index is now a plain list: it no longer opens pages itself. Its `<title>` names the
  project, so windows of different projects can be told apart.
- Server: new `/page-seen`, `/page-bye` and `/live?page=` endpoints; `/seen`, `/bye`,
  `/live?list=` from 1.6.0 removed.

## 1.6.1 (2026-12-03)
- Index: dropped the help-text footer.

## 1.6.0 (2026-12-03)
### Added
- Index rows get an **Autoopen** switch and a **Delete** button, saved by a small localhost
  server (`scripts/webme-server.py`, token-protected). Autoopen off replaces "retired";
  pre-1.6 retired lists migrate automatically.
- Banner on the index when the browser blocks it from opening pages (removed again in 1.7.0).

### Fixed
- An outdated webme server (from an older plugin version or an edited script) kept running
  after an update; it's now replaced automatically.
- Reopening Claude opened a second index window when one was already open.
- The SKILL.md snippet for a project's list path used `pwd`, whose trailing newline became
  `_`, so the session-start hook never found those lists. Fixed, and such lists are merged
  into the right one automatically.

## 1.5.0 (2026-11-30)
- Pages can hold anything the agent can generate, not just summaries: diagrams, reports,
  explainers, checklists, mockups, code walkthroughs.

## 1.4.1 (2026-11-30)
- KDE Plasma 6: the page's window is pulled to the current desktop and focused; the browser
  launch is fully detached.

## 1.4.0 (2026-11-27)
- Index page (Active + Retired) opens first when there are 2+ pages; its links switch to the
  page's tab.

## 1.3.0 (2026-11-27)
- Pages belong to the project, persist across `/clear`, and never expire; cleanup on request.

## 1.2.0 (2026-11-27)
- Several pages open as tabs of one new window.

## 1.1.0 (2026-11-26)
- Per-conversation open list; retire a page without deleting it.

## 1.0.2 (2026-11-26)
- Resume reopens every page of the conversation, snapshots included.

## 1.0.1 (2026-11-26)
- Pages open in a new window, so they land on the current workspace.

## 1.0.0 (2026-11-26)
- First release: live web pages that summarize your AI coding conversation.
