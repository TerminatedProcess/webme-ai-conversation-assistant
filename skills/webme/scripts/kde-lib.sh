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
