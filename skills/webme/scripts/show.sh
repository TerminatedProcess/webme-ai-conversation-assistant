#!/usr/bin/env bash
# Show webme pages: open the ones that aren't already open on the Claude session's workspace.
# The one entry point for opening pages. Claude runs it after creating or updating pages; the
# session-start hook runs it with no pages (= the project's index + its Autoopen pages).
#
# Usage: show.sh [--load] [--all] <open-list.txt> [<page.html> ...]     → prints the pages it opened
#
#  --load  the user asked for it ("webme load", the index's Open All). Pages named on the command
#          line open even when Autoopen is off or they look open already, and on KDE they open as
#          tabs in any window of the browser on the session's desktop (not only one that already
#          shows this project). With no pages named, it works like the plain call.
#  --all   add every page on the list (Autoopen ignored); the not-named ones are skipped when
#          already open.
#          The index's Open All button runs `show.sh --load --all`.
#
# Rules:
#  1. Open on the session's workspace: the desktop holding this Claude session's terminal window
#     (KDE Plasma; see kde-lib.sh), which may not be the one the user is looking at. open-page.sh
#     opens one new window and moves it there. Elsewhere: the current workspace.
#  2. Open in the default or designated browser (~/webme/.browser, read by open-page.sh).
#  3. Never open a second copy. A page counts as open when it reported in to webme-server in
#     the last 75 s (every page carries a beacon; pages reload every 15 s) AND, on KDE Plasma,
#     a window on the session's desktop shows one of this project's pages or its index (a caption
#     shows only the active tab, so any of them means "this project's window is here").
#     Elsewhere, liveness alone decides. Without python3 nothing can be checked: it opens.
# Pages with Autoopen off are only opened by --load (named) or --all; the index is always a candidate.
set -u
load=0 all=0
while [[ ${1:-} == --* ]]; do
  case $1 in --load) load=1 ;; --all) all=1 ;; *) echo "show.sh: unknown option $1" >&2; exit 2 ;; esac
  shift
done
list=$1; shift
here=$(cd "$(dirname "$0")" && pwd)
noauto=${list%.txt}.noauto.txt
index=$(bash "$here/make-index.sh" "$list")   # also starts the server and adds the beacons

# Candidates. forced = pages named with --load: opened even if Autoopen is off or they look open.
cands=() forced=()
(( load )) && forced=("$@")
if (( $# || all )); then
  cands=("$@")
  (( all )) && [[ -f $list ]] && while IFS= read -r f; do cands+=("$f"); done < <(awk 1 "$list")
else
  cands=("$index")
  [[ -f $list ]] && while IFS= read -r f; do cands+=("$f"); done < <(awk 1 "$list")
fi
isforced() { printf '%s\n' "${forced[@]}" | grep -qxF "$1"; }
want=()
for p in "${cands[@]}"; do
  [[ -n $p && -f $p ]] || continue
  (( ! all )) && ! isforced "$p" && [[ $p != "$index" ]] && grep -qxF "$p" "$noauto" 2>/dev/null && continue
  printf '%s\n' "${want[@]}" | grep -qxF "$p" || want+=("$p")
done
(( ${#want[@]} )) || exit 0

# KDE Plasma: captions of the normal windows on the session's desktop (kde-lib.sh).
source "$here/kde-lib.sh"
kde_here() {
  local tag="webme-here-$$-$RANDOM" js
  js="${TMPDIR:-/tmp}/$tag.js"
  { webme_kwin_target_js "${PWD##*/}"; cat <<EOF
const cur = target();
for (const w of workspace.windowList()) {
  if (!w.normalWindow) continue;
  if (w.desktops.length && !w.desktops.includes(cur)) continue;
  print("$tag|" + (w.caption || ""));
}
print("$tag-end");
EOF
  } >"$js"
  webme_kwin_query "$tag" "$js"
}

live=""
command -v python3 >/dev/null && live=$(python3 "$here/webme-server.py" --live "${want[@]}")
here_ok=1
if [[ -n $live ]] && captions=$(kde_here); then
  here_ok=0
  mapfile -t titles < <(webme_project_titles "$list" "$index")
  while IFS= read -r c; do
    for t in "${titles[@]}"; do [[ -n $t && $c == "$t"* ]] && { here_ok=1; break 2; }; done
  done <<<"$captions"
fi

open=()
for p in "${want[@]}"; do
  (( here_ok )) && ! isforced "$p" && grep -qxF "$p" <<<"$live" && continue
  open+=("$p")
done
(( ${#open[@]} )) || exit 0
# The list and index let open-page.sh find this project's window and add tabs to it.
WEBME_LIST=$list WEBME_INDEX=$index WEBME_ANYWIN=$load bash "$here/open-page.sh" "${open[@]}"
printf '%s\n' "${open[@]}"
