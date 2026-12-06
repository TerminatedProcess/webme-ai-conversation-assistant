# Shared by show.sh and open-page.sh (sourced). KDE Plasma 6 only.
#
# "The session's desktop": the virtual desktop holding the terminal (or IDE) window of the
# Claude session that runs these scripts. Found by walking our parent pids (bash → claude →
# shell → konsole …) and asking KWin which window belongs to one of them. Pages open and are
# looked for THERE, not on whatever desktop the user is looking at now (they may be busy in
# another session on another desktop).

# Comma-separated pids from this shell up to (not including) pid 1. Linux /proc only.
webme_pid_chain() {
  local p=$$ out=() pp
  while [[ $p -gt 1 && -r /proc/$p/stat ]]; do
    out+=("$p")
    pp=$(sed 's/.*) //' "/proc/$p/stat" | cut -d' ' -f2)   # after "(comm) ": state ppid …
    [[ $pp =~ ^[0-9]+$ ]] || break
    p=$pp
  done
  local IFS=,; printf '%s' "${out[*]}"
}

# JS for a KWin script: defines target(), the session's desktop. Falls back to the current
# desktop when no window of ours is found (e.g. not started from a terminal window).
# $1 = a hint (the project directory's name) to pick the right window when several windows
# share one pid (Konsole single-process mode).
webme_kwin_target_js() {
  local hint=${1//\\/\\\\}; hint=${hint//\"/\\\"}
  cat <<EOF
const webmePids = [$(webme_pid_chain)], webmeHint = "$hint";
function target() {
  let best = null, rank = 1e9;
  for (const w of workspace.windowList()) {
    const i = webmePids.indexOf(w.pid);
    if (i < 0) continue;
    const r = i * 2 - ((webmeHint && (w.caption || "").includes(webmeHint)) ? 1 : 0);
    if (r < rank) { rank = r; best = w; }
  }
  if (!best || !best.desktops.length) return workspace.currentDesktop;
  return best.desktops.includes(workspace.currentDesktop) ? workspace.currentDesktop : best.desktops[0];
}
EOF
}

# Run a KWin script and print what it reports. KWin scripts can't return values, so the
# script print()s lines tagged "$1|…" plus a final "$1-end", and we read them back from the
# journal. $1 = unique tag, $2 = the script file (deleted afterwards). Returns 1 when KDE,
# qdbus or journalctl is missing, or the script never finished.
webme_kwin_query() {
  local tag=$1 js=$2 q id out="" i
  q=$(command -v qdbus6 || command -v qdbus) || { rm -f "$js"; return 1; }
  [[ ${XDG_CURRENT_DESKTOP:-} == *KDE* ]] && command -v journalctl >/dev/null || { rm -f "$js"; return 1; }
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

# Caption prefixes that mark a window as this project's webme window: the index's title
# without its " · N pages" tail (the count changes as pages are added, and an open tab
# shows the old count until it reloads), plus each listed page's title. One per line.
# Common HTML entities are decoded: a caption shows "&", the <title> source says "&amp;".
# $1 = open-list file, $2 = index page.
webme_project_titles() {
  local list=$1 index=$2 t f
  t=$(grep -o -m1 '<title>[^<]*</title>' "$index" 2>/dev/null | sed 's/<[^>]*>//g; s/ · [0-9]* pages\{0,1\}$/ · /' | webme_unentity)
  [[ -n $t ]] && printf '%s\n' "$t"
  [[ -f $list ]] || return 0
  while IFS= read -r f; do
    [[ -f $f ]] || continue
    t=$(grep -o -m1 '<title>[^<]*</title>' "$f" 2>/dev/null | sed 's/<[^>]*>//g' | webme_unentity)
    [[ -n $t ]] && printf '%s\n' "$t"
  done < <(awk 1 "$list")
}
webme_unentity() { sed 's/&lt;/</g; s/&gt;/>/g; s/&quot;/"/g; s/&#39;/'"'"'/g; s/&#x27;/'"'"'/g; s/&amp;/\&/g'; }
