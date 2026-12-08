#!/usr/bin/env bash
# Open webme pages in ONE NEW browser window, so they appear on the workspace /
# virtual desktop you're on. (A new tab would join the browser's existing
# window, wherever that window is.) Several pages = several tabs of that one
# new window.
#
# Exception (KDE Plasma, run from show.sh): if a window of the browser on the session's
# desktop already shows this project's index or one of its pages, the pages open as tabs
# there instead (kde_reuse, below).
#
# Usage: open-page.sh <page.html> [<page.html> ...]
# Browser: ~/webme/.browser — "default" or a command/path for a specific browser.
# Works on Linux, macOS and Windows (Git Bash). Chromium-family browsers
# (Chrome, Edge, Brave, Vivaldi, Opera) and Firefox all accept --new-window.
set -u
(( $# )) || exit 0
browser=$(head -1 "$HOME/webme/.browser" 2>/dev/null); browser=${browser:-default}

# KDE Plasma 6: the page belongs on the desktop of the Claude session that opened it
# (kde-lib.sh: the desktop of its terminal window), not wherever the browser puts it: the
# user may be busy in another session on another desktop, and a cold-starting browser may
# restore it in a window on yet another one. So for 20 s, watch for a window whose title
# starts with one of the pages' <title>s and move it to the session's desktop. It is
# focused only if that is the desktop the user is on. Each window is moved once. No-op
# outside KDE.
kde_follow() {
  local q; q=$(command -v qdbus6 || command -v qdbus) || return 0
  [[ ${XDG_CURRENT_DESKTOP:-} == *KDE* ]] || return 0
  source "$(dirname "$0")/kde-lib.sh"
  local titles=() p t
  for p in "$@"; do
    t=$(grep -o -m1 '<title>[^<]*</title>' "$p" 2>/dev/null | sed 's/<[^>]*>//g' | webme_unentity)
    [[ -n $t ]] && titles+=("$t")
  done
  (( ${#titles[@]} )) || return 0
  local name="webme-follow-$$" js="${TMPDIR:-/tmp}/webme-follow-$$.js" json
  json=$(printf '%s\n' "${titles[@]}" | sed 's/\\/\\\\/g; s/"/\\"/g; s/.*/"&"/' | paste -sd, -)
  { webme_kwin_target_js "${PWD##*/}"; cat <<EOF
const T = target();
const titles = [$json];
const done = new Set();
function check(w) {
  if (!w || done.has(w.internalId.toString())) return;
  if (!titles.some(t => (w.caption || "").startsWith(t))) return;
  done.add(w.internalId.toString());
  w.desktops = [T];
  if (T === workspace.currentDesktop) workspace.activeWindow = w;
}
function watch(w) { check(w); w.captionChanged.connect(() => check(w)); }
if (typeof workspace.windowList === "function") {
  // Windows already showing a page (an older tab the user placed) are left alone.
  workspace.windowList().forEach(w => {
    if (titles.some(t => (w.caption || "").startsWith(t))) done.add(w.internalId.toString());
    watch(w);
  });
  workspace.windowAdded.connect(watch);
}
EOF
  } > "$js"
  local id; id=$("$q" org.kde.KWin /Scripting org.kde.kwin.Scripting.loadScript "$js" "$name" 2>/dev/null) || return 0
  "$q" org.kde.KWin "/Scripting/Script$id" org.kde.kwin.Script.run >/dev/null 2>&1
  # Unload after 20 s, detached so this script returns immediately.
  setsid -f bash -c "sleep 20; '$q' org.kde.KWin /Scripting org.kde.kwin.Scripting.unloadScript '$name' >/dev/null 2>&1; rm -f '$js'" >/dev/null 2>&1 </dev/null
}

# KDE Plasma: reuse this project's window if it is on the session's desktop (issue #3). A
# browser adds a plain-URL tab to its last-active window, so the window is activated first.
# Only when the session's desktop is the one on screen: activating a window elsewhere would
# switch desktops under the user, so there it falls back to a new window. The window must
# belong to the browser being launched (resourceClass vs the command's name), or the tab
# would go to some other window of that browser. Needs WEBME_LIST/WEBME_INDEX from show.sh.
# WEBME_ANYWIN=1 (show.sh --load): with no project window there, any window of the browser on
# the session's desktop will do.
# $1 = browser command. Returns 0 when a window was activated.
kde_reuse() {
  [[ -n ${WEBME_LIST:-} && -n ${WEBME_INDEX:-} ]] || return 1
  source "$(dirname "$0")/kde-lib.sh"
  local titles json tag="webme-reuse-$$-$RANDOM" js b out
  mapfile -t titles < <(webme_project_titles "$WEBME_LIST" "$WEBME_INDEX")
  (( ${#titles[@]} )) || return 1
  json=$(printf '%s\n' "${titles[@]}" | sed 's/\\/\\\\/g; s/"/\\"/g; s/.*/"&"/' | paste -sd, -)
  b=$(basename "${1%% *}"); b=${b%-stable}; b=${b%-bin}; b=${b,,}
  js="${TMPDIR:-/tmp}/$tag.js"
  { webme_kwin_target_js "${PWD##*/}"; cat <<EOF
const T = target(), titles = [$json], b = "$b", anyWin = ${WEBME_ANYWIN:-0} === 1;
let hit = null, any = null;
if (T === workspace.currentDesktop) {
  for (const w of workspace.windowList()) {
    if (!w.normalWindow) continue;
    if (w.desktops.length && !w.desktops.includes(T)) continue;
    const rc = (w.resourceClass || "").toString().toLowerCase();
    if (!b || !rc || !(rc.includes(b) || b.includes(rc))) continue;
    if (titles.some(t => (w.caption || "").startsWith(t))) { hit = w; break; }
    if (!any) any = w;
  }
}
if (!hit && anyWin) hit = any;
if (hit) { workspace.activeWindow = hit; print("$tag|reused"); }
print("$tag-end");
EOF
  } >"$js"
  out=$(webme_kwin_query "$tag" "$js") || return 1
  [[ $out == reused ]]
}

case "$(uname -s)" in
  Darwin)
    # macOS opens on the current Space unless the app is pinned to another one.
    if [[ $browser == default ]]; then open "$@"; else open -a "$browser" "$@"; fi
    ;;

  MINGW*|MSYS*|CYGWIN*)
    wins=(); for p in "$@"; do wins+=("$(cygpath -w "$p" 2>/dev/null || echo "$p")"); done
    if [[ $browser == default ]]; then
      # Look up the default browser's executable so we can ask for a new window.
      progid=$(reg.exe query 'HKCU\Software\Microsoft\Windows\Shell\Associations\UrlAssociations\http\UserChoice' //v ProgId 2>/dev/null | awk '/ProgId/{print $NF}' | tr -d '\r')
      exe=$(reg.exe query "HKCR\\$progid\\shell\\open\\command" //ve 2>/dev/null | grep -o '"[^"]*\.exe"' | head -1 | tr -d '"')
      if [[ -n $exe ]]; then "$exe" --new-window "${wins[@]}" >/dev/null 2>&1 &
      else for w in "${wins[@]}"; do cmd.exe //c start "" "$w"; done; fi
    else
      "$browser" --new-window "${wins[@]}" >/dev/null 2>&1 &
    fi
    ;;

  *)  # Linux / BSD
    urls=(); for p in "$@"; do urls+=("file://$p"); done
    cmd=$browser
    if [[ $browser == default ]]; then
      desktop=$(xdg-settings get default-web-browser 2>/dev/null)
      for d in "${XDG_DATA_HOME:-$HOME/.local/share}/applications" /usr/local/share/applications /usr/share/applications; do
        [[ -n $desktop && -f $d/$desktop ]] && { cmd=$(grep -m1 '^Exec=' "$d/$desktop" | sed 's/^Exec=//; s/ %[a-zA-Z]//g'); break; }
      done
      [[ $cmd == default ]] && { for u in "${urls[@]}"; do setsid -f xdg-open "$u" >/dev/null 2>&1 </dev/null; done; exit 0; }
    fi
    # -f + </dev/null: fully detached, or the browser can die with the calling shell.
    if kde_reuse "$cmd"; then
      sleep 0.3   # let the browser register the focus change before it picks a window
      setsid -f $cmd "${urls[@]}" >/dev/null 2>&1 </dev/null
    else
      kde_follow "$@"
      setsid -f $cmd --new-window "${urls[@]}" >/dev/null 2>&1 </dev/null
    fi
    ;;
esac
