#!/usr/bin/env bash
# Show webme pages: open the ones that aren't already open on the Claude session's workspace.
# The one entry point for opening pages. Claude runs it after creating or updating pages; the
# session-start hook runs it with no pages (= the project's index + its Autoopen pages).
#
# Usage: show.sh <open-list.txt> [<page.html> ...]     → prints the pages it opened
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
# Pages with Autoopen off are never opened by this script; the index is always a candidate.
set -u
list=$1; shift
here=$(cd "$(dirname "$0")" && pwd)
noauto=${list%.txt}.noauto.txt
index=$(bash "$here/make-index.sh" "$list")   # also starts the server and adds the beacons

# Candidates.
cands=()
if (( $# )); then cands=("$@")
else
  cands=("$index")
  [[ -f $list ]] && while IFS= read -r f; do cands+=("$f"); done < <(awk 1 "$list")
fi
want=()
for p in "${cands[@]}"; do
  [[ -n $p && -f $p ]] || continue
  [[ $p != "$index" ]] && grep -qxF "$p" "$noauto" 2>/dev/null && continue
  printf '%s\n' "${want[@]}" | grep -qxF "$p" || want+=("$p")
done
(( ${#want[@]} )) || exit 0

# KDE Plasma: captions of the normal windows on the session's desktop. KWin scripts can't
# return values, so the script print()s them with a unique tag and we read the journal.
source "$here/kde-lib.sh"
kde_here() {
  local q; q=$(command -v qdbus6 || command -v qdbus) || return 1
  [[ ${XDG_CURRENT_DESKTOP:-} == *KDE* ]] && command -v journalctl >/dev/null || return 1
  local tag="webme-here-$$-$RANDOM" js id out="" i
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
  id=$("$q" org.kde.KWin /Scripting org.kde.kwin.Scripting.loadScript "$js" "$tag" 2>/dev/null) || { rm -f "$js"; return 1; }
  "$q" org.kde.KWin "/Scripting/Script$id" org.kde.kwin.Script.run >/dev/null 2>&1
  for i in $(seq 20); do
    out=$(journalctl --user -b --since -30s -o cat 2>/dev/null | grep -F "$tag")
    grep -qF "$tag-end" <<<"$out" && break
    sleep 0.1
  done
  "$q" org.kde.KWin /Scripting org.kde.kwin.Scripting.unloadScript "$tag" >/dev/null 2>&1
  rm -f "$js"
  grep -qF "$tag-end" <<<"$out" || return 1
  sed -n "s/^.*$tag|//p" <<<"$out"
}

live=""
command -v python3 >/dev/null && live=$(python3 "$here/webme-server.py" --live "${want[@]}")
here_ok=1
if [[ -n $live ]] && captions=$(kde_here); then
  here_ok=0
  title() { grep -o -m1 '<title>[^<]*</title>' "$1" 2>/dev/null | sed 's/<[^>]*>//g'; }
  titles=("$(title "$index")")
  [[ -f $list ]] && while IFS= read -r f; do [[ -f $f ]] && titles+=("$(title "$f")"); done < <(awk 1 "$list")
  while IFS= read -r c; do
    for t in "${titles[@]}"; do [[ -n $t && $c == "$t"* ]] && { here_ok=1; break 2; }; done
  done <<<"$captions"
fi

open=()
for p in "${want[@]}"; do
  (( here_ok )) && grep -qxF "$p" <<<"$live" && continue
  open+=("$p")
done
(( ${#open[@]} )) || exit 0
bash "$here/open-page.sh" "${open[@]}"
printf '%s\n' "${open[@]}"
