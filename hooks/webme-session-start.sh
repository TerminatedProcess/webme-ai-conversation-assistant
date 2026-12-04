#!/usr/bin/env bash
# SessionStart hook for the `webme` skill (https://github.com/TerminatedProcess/webme-ai-conversation-assistant).
# Pages belong to a PROJECT (the directory Claude Code started in), not to one conversation.
# Open list: ~/webme/.open/<project-key>.txt, one absolute page path per line; key = the directory with
# every character outside [A-Za-z0-9._-] turned into "_".
# Pages with Autoopen off are listed in <key>.noauto.txt next to it. Nothing is ever deleted or expired
# by this hook. Index page: ~/webme/.index/<key>.html, rebuilt on every event by scripts/make-index.sh
# (which also starts scripts/webme-server.py, the action server behind its Autoopen/Delete controls).
# startup / resume → open the index (whenever the list has a page); it opens the Autoopen pages itself
#                    as tabs (so its links switch to them). Then remind Claude.
# clear / compact  → remind only (the pages are still open in the browser).
command -v jq >/dev/null || exit 0          # needs jq; without it, do nothing
[[ "$CLAUDE_CODE_REMOTE" == "true" ]] && exit 0   # cloud session: no local browser
input=$(cat)
source=$(jq -r '.source // empty' <<<"$input")
sid=$(jq -r '.session_id // empty' <<<"$input")
cwd=$(jq -r '.cwd // empty' <<<"$input"); cwd=${cwd:-${CLAUDE_PROJECT_DIR:-$PWD}}
command -v cygpath >/dev/null && cwd=$(cygpath -u "$cwd")   # Windows: same form as Git Bash's pwd
case "$source" in startup|resume|clear|compact) ;; *) exit 0 ;; esac

key=$(printf %s "$cwd" | tr -c 'A-Za-z0-9._-' _)
openlist="$HOME/webme/.open/$key.txt"

# Before 1.6.0 the SKILL.md snippet keyed lists off `pwd` output, whose newline became a trailing "_"
# (<key>_.txt), so this hook never found them. Merge such a list (and its .noauto/.retired lists) into
# the real one. Skipped if a directory named "<cwd>_" exists: then <key>_ may be that project's own list.
bad="$HOME/webme/.open/${key}_.txt"
if [[ -f "$bad" && ! -e "${cwd}_" ]]; then
  for ext in .txt .noauto.txt .retired.txt; do
    src="${bad%.txt}$ext" dst="${openlist%.txt}$ext"
    [[ -f "$src" ]] || continue
    [[ -s "$dst" && -n $(tail -c1 "$dst") ]] && echo >>"$dst"   # no trailing newline → add one first
    awk 1 "$src" >>"$dst" && rm -f "$src"
  done
  rm -f "$HOME/webme/.index/${key}_.html"
fi

# Migrate a pre-1.3.0 per-conversation list into the project list.
old="$HOME/webme/.open/$sid.txt"
if [[ -n "$sid" && -f "$old" && "$old" != "$openlist" ]]; then
  mkdir -p "${openlist%/*}"; cat "$old" >>"$openlist"; rm -f "$old"
fi
[[ -f "$openlist" ]] || exit 0

# Drop lines whose files are gone and duplicates, then rewrite the list.
pages=()
while IFS= read -r f; do
  [[ -n "$f" && -f "$f" ]] && pages+=("$f")
done < <(awk '!seen[$0]++' "$openlist")
tmp=$(mktemp "$openlist.XXXXXX") && { (( ${#pages[@]} )) && printf '%s\n' "${pages[@]}" >"$tmp" || : >"$tmp"; } && mv "$tmp" "$openlist"
(( ${#pages[@]} )) || exit 0

noauto="${openlist%.txt}.noauto.txt"
list=""
for p in "${pages[@]}"; do
  kind=$(grep -o 'name="webme-kind" content="[a-z]*"' "$p" | sed 's/.*content="//; s/"//'); kind=${kind:-living}
  purpose=$(grep -o 'name="webme-purpose" content="[^"]*"' "$p" | sed 's/.*content="//; s/"$//')
  off=""; grep -qxF "$p" "$noauto" 2>/dev/null && off=" (autoopen off)"
  list+="- $p [$kind]$off${purpose:+ — $purpose}"$'\n'
done
scripts="${CLAUDE_PLUGIN_ROOT:-$(dirname "$0")/..}/skills/webme/scripts"
index=$(bash "$scripts/make-index.sh" "$openlist")
# Skip when this project's index is already open in the browser (it reports in on every load):
# opening another would open every Autoopen page a second time.
if [[ "$source" == startup || "$source" == resume ]] &&
   ! { command -v python3 >/dev/null && python3 "$scripts/webme-server.py" --live "$openlist"; }; then
  bash "$scripts/open-page.sh" "$index"
fi

jq -n --arg l "$list" --arg f "$openlist" --arg i "$index" --arg s "$scripts" '{
  hookSpecificOutput: {
    hookEventName: "SessionStart",
    additionalContext: ("webme is ACTIVE for this project. Pages (the index opens them in the browser; do not reopen):\n" + $l + "Open list: " + $f + " (new page = append its path; stop auto-opening = add the path to the .noauto.txt list next to it; delete only when the user asks). After any list change run: bash " + $s + "/make-index.sh " + $f + " (rebuilds the index page " + $i + ").\nThese pages carry over across /clear and new conversations: continue them. Keep living pages updated every turn per the webme skill (clear old chg markers, mark new changes with class chg); keep all pages on the list in sync: when data changes, update every page that shows it, snapshots included. For a new webme request, decide per the skill whether it adds to one of these or starts a new page.")
  }
}'
