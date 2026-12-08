#!/usr/bin/env bash
# Build the project's webme index page: one row per page on the open list.
# The index is a list: it opens nothing itself (scripts/show.sh opens pages). It also adds the
# beacon snippet to every page on the list, so the server knows which pages are open.
# Each row has an Autoopen switch and a Delete button; they talk to webme-server.py
# (127.0.0.1:$WEBME_PORT), which this script starts when it isn't running.
#
# Usage: make-index.sh <open-list.txt>     → prints the index path
# Autoopen off: <open-list>.noauto.txt next to it (same name, ".noauto.txt").
set -u
umask 077   # the index embeds the server token: owner-only
list=$1
noauto=${list%.txt}.noauto.txt
key=$(basename "${list%.txt}")
out="$HOME/webme/.index/$key.html"
here=$(cd "$(dirname "$0")" && pwd)
port=${WEBME_PORT:-$((7317 + $(id -u) % 1000))}
mkdir -p "${out%/*}"; chmod 700 "${out%/*}"

# Pre-1.6 retired list → back on the open list with Autoopen off (nothing is lost).
retired=${list%.txt}.retired.txt
if [[ -f $retired ]]; then
  [[ -s $list && -n $(tail -c1 "$list") ]] && echo >>"$list"   # no trailing newline → add one first
  while IFS= read -r f; do
    [[ -n $f ]] || continue
    grep -qxF "$f" "$list" 2>/dev/null || echo "$f" >>"$list"
    grep -qxF "$f" "$noauto" 2>/dev/null || echo "$f" >>"$noauto"
  done < <(awk 1 "$retired")   # awk adds a missing final newline
  rm "$retired"
fi

# Action server: start it when none is running or the running one is outdated (another plugin
# version or an edited script; --check asks that one to quit). Needs python3; without it the
# controls show as offline.
if command -v python3 >/dev/null && ! python3 "$here/webme-server.py" --check; then
  if command -v setsid >/dev/null; then setsid -f python3 "$here/webme-server.py" </dev/null >/dev/null 2>&1
  else nohup python3 "$here/webme-server.py" </dev/null >/dev/null 2>&1 & fi
  for _ in 1 2 3 4 5 6 7 8 9 10; do [[ -s $HOME/webme/.server-token ]] && break; sleep 0.1; done
fi
token=$(cat "$HOME/webme/.server-token" 2>/dev/null)

esc() { sed 's/&/\&amp;/g; s/</\&lt;/g; s/>/\&gt;/g; s/"/\&quot;/g' <<<"$1"; }
meta() { grep -o "name=\"$2\" content=\"[^\"]*\"" "$1" 2>/dev/null | head -1 | sed 's/.*content="//; s/"$//'; }
url() { local p=$1; p=${p//%/%25}; p=${p// /%20}; p=${p//#/%23}; p=${p//\"/%22}; p=${p//</%3C}; p=${p//>/%3E}; p=${p//\'/%27}; p=${p//&/%26}; printf 'file://%s' "$p"; }

n=0; nauto=0; rows=""; pages=()
if [[ -f $list ]]; then
  while IFS= read -r f; do
    [[ -n $f && -f $f ]] || continue
    pages+=("$f")
    n=$((n+1))
    auto=1; grep -qxF "$f" "$noauto" 2>/dev/null && auto=0
    nauto=$((nauto+auto))
    title=$(grep -o '<title>[^<]*</title>' "$f" | head -1 | sed 's/<[^>]*>//g')
    kind=$(meta "$f" webme-kind); [[ $kind =~ ^[a-z]+$ ]] || kind=living
    ts=$(date -r "$f" +%s 2>/dev/null)
    name=$(esc "webme-$(basename "$f" .html)")
    checked=""; cls=""; (( auto )) && checked=" checked" || cls=" noauto"
    rows+=$(printf '<li class="%s%s" data-path="%s"><label class="auto" title="Open this page automatically with the index"><input type="checkbox"%s><span class="sw"></span><span class="lbl">auto</span></label><a class="row" href="%s" target="%s" data-name="%s" data-ts="%s" data-auto="%s"><span class="main"><span class="title">%s<span class="fresh">updated</span></span><span class="purpose">%s</span><span class="file">%s</span></span><span class="side"><span class="kind">%s</span><span class="ago"></span></span></a><button class="del" type="button" title="Delete this page (removes the file)" aria-label="Delete"><svg viewBox="0 0 24 24" width="17" height="17" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><path d="M4 7h16M10 11v6M14 11v6M6 7l1 12a2 2 0 0 0 2 2h6a2 2 0 0 0 2-2l1-12M9 7V4h6v3"/></svg><span>Delete?</span></button></li>' \
      "$kind" "$cls" "$(esc "$f")" "$checked" "$(url "$f")" "$name" "$name" "$ts" "$auto" \
      "$(esc "${title:-$(basename "$f")}")" "$(esc "$(meta "$f" webme-purpose)")" "$(esc "$(basename "$f")")" "$kind")$'\n'
  done < <(awk '!seen[$0]++' "$list")
fi

# Beacon in every page (keeps their mtimes), so show.sh can tell which are open.
(( ${#pages[@]} )) && command -v python3 >/dev/null && python3 "$here/webme-server.py" --inject "${pages[@]}"

proj=$(esc "$key"); proj=${proj#_}; proj=/${proj//_//}   # best-effort readable project path
cat >"$out" <<EOF
<!doctype html><html><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>webme · ${proj##*/} · $n page$( ((n==1)) || echo s)</title>
<style>
:root{color-scheme:light dark;
  --ground:#f7f5f0;--surface:#fff;--line:#e4dfd3;--ink:#1d1b16;--mut:#5f5a4f;
  --acc:#c25e00;--acc-tint:#fdeedd;--acc-line:#f3cfa6;--off:#cfc9bc;
  --liv:#2b7a3d;--liv-tint:#e3f3e6;--snap:#1c62b0;--snap-tint:#e2edf9;--hover:#fbf6ee;
  --bad:#b42318;--bad-tint:#fde8e6;--bad-ink:#fff}
@media (prefers-color-scheme:dark){:root{
  --ground:#16150f;--surface:#1f1e18;--line:#34312a;--ink:#ece8df;--mut:#a59f92;
  --acc:#ff9f45;--acc-tint:#33230f;--acc-line:#5a3b17;--off:#4a463d;
  --liv:#7fd18f;--liv-tint:#1b2e1f;--snap:#8cbcf2;--snap-tint:#172535;--hover:#26241d;
  --bad:#ff8a7a;--bad-tint:#3a1a16;--bad-ink:#2a0d08}}
*{box-sizing:border-box}
html{background:var(--ground);scrollbar-color:var(--line) var(--ground)}
body{margin:0;font:15px/1.5 system-ui,sans-serif;color:var(--ink)}
::selection{background:var(--acc-line);color:var(--ink)}
.shell{background:var(--acc-tint);border-bottom:1px solid var(--acc-line)}
.bar{max-width:880px;margin:0 auto;padding:1.4rem 1.25rem 1.2rem;display:flex;align-items:center;justify-content:space-between;gap:1rem;flex-wrap:wrap}
h1{margin:0;font-size:1.35rem;font-weight:700;letter-spacing:-.015em}
h1 span{color:var(--acc)}
.proj{margin-top:.15rem;color:var(--mut);font:.82rem/1.4 ui-monospace,monospace;overflow-wrap:anywhere}
.counts{display:flex;gap:1.2rem;font-variant-numeric:tabular-nums}
.counts div{text-align:right;color:var(--mut);font-size:.78rem}
.counts b{display:block;color:var(--ink);font-size:1.3rem;line-height:1.1}
main{max-width:880px;margin:0 auto;padding:1.6rem 1.25rem 3rem}
.banner{display:none;margin:0 0 1rem;padding:.6rem .9rem;border:1px solid var(--acc-line);background:var(--acc-tint);border-radius:8px;font-size:.85rem;color:var(--ink)}
.banner code{font:.78rem ui-monospace,monospace;overflow-wrap:anywhere}
.offline .banner.off{display:block}
ul{list-style:none;margin:0;padding:0;background:var(--surface);border:1px solid var(--line);border-radius:10px;overflow:hidden;box-shadow:0 1px 2px rgba(40,30,10,.05),0 4px 14px rgba(40,30,10,.04)}
li{display:flex;align-items:stretch;transition:opacity .25s,background .15s}
li+li{border-top:1px solid var(--line)}
li:hover{background:var(--hover)}
li.gone{opacity:0}
.auto{flex:none;display:flex;flex-direction:column;align-items:center;gap:.2rem;padding:.95rem 0 .8rem 1.1rem;cursor:pointer;user-select:none}
.auto input{position:absolute;opacity:0;pointer-events:none}
.sw{width:32px;height:18px;border-radius:999px;background:var(--off);position:relative;transition:background .18s}
.sw::after{content:"";position:absolute;top:2px;left:2px;width:14px;height:14px;border-radius:50%;background:#fff;box-shadow:0 1px 2px rgba(0,0,0,.3);transition:transform .18s cubic-bezier(.16,1,.3,1)}
.auto input:checked+.sw{background:var(--acc)}
.auto input:checked+.sw::after{transform:translateX(14px)}
.auto input:focus-visible+.sw{outline:2px solid var(--acc);outline-offset:2px}
.lbl{font-size:.66rem;font-weight:650;letter-spacing:.04em;text-transform:uppercase;color:var(--mut)}
.auto input:checked~.lbl{color:var(--acc)}
.row{flex:1;min-width:0;display:flex;justify-content:space-between;align-items:flex-start;gap:1.2rem;padding:.85rem .9rem;color:inherit;text-decoration:none}
.row:focus-visible{outline:2px solid var(--acc);outline-offset:-2px;border-radius:9px}
.main{display:flex;flex-direction:column;gap:.15rem;min-width:0}
.title{font-weight:650;font-size:1rem;color:var(--ink);text-wrap:balance}
.row:hover .title{text-decoration:underline;text-decoration-color:var(--acc);text-underline-offset:3px}
.purpose{color:var(--mut);font-size:.9rem;max-width:65ch}
.file{color:var(--mut);font:.75rem/1.4 ui-monospace,monospace;opacity:.85}
.side{display:flex;flex-direction:column;align-items:flex-end;gap:.35rem;flex:none}
.kind{font-size:.72rem;font-weight:650;padding:.1rem .5rem;border-radius:999px;color:var(--liv);background:var(--liv-tint)}
.snapshot .kind{color:var(--snap);background:var(--snap-tint)}
.ago{color:var(--mut);font-size:.78rem;font-variant-numeric:tabular-nums;white-space:nowrap}
.fresh{display:none;margin-left:.55rem;vertical-align:.1em;font-size:.68rem;font-weight:700;color:var(--acc);background:var(--acc-tint);border:1px solid var(--acc-line);border-radius:999px;padding:0 .45rem}
.is-fresh .fresh{display:inline-block}
.noauto .title{color:var(--mut);font-weight:600}
.noauto .kind{color:var(--mut);background:transparent;box-shadow:inset 0 0 0 1px var(--line)}
.del{flex:none;align-self:center;margin:0 .8rem 0 0;display:flex;align-items:center;gap:.3rem;height:32px;min-width:32px;justify-content:center;padding:0 .45rem;border:1px solid transparent;border-radius:7px;background:none;color:var(--mut);font:600 .78rem system-ui,sans-serif;cursor:pointer;opacity:.55;transition:opacity .15s,color .15s,background .15s}
li:hover .del,.del:focus-visible{opacity:1}
.del:hover{color:var(--bad);background:var(--bad-tint)}
.del:focus-visible{outline:2px solid var(--acc);outline-offset:1px}
.del span{display:none}
.del.armed{opacity:1;color:var(--bad-ink);background:var(--bad);border-color:var(--bad)}
.del.armed span{display:inline}
.openall{display:flex;align-items:center;gap:.4rem;height:36px;padding:0 .9rem;border:1px solid var(--acc);border-radius:8px;background:var(--acc);color:var(--bad-ink);font:650 .85rem system-ui,sans-serif;cursor:pointer}
.openall:hover{filter:brightness(1.08)}
.openall:focus-visible{outline:2px solid var(--acc);outline-offset:2px}
.openall:disabled{opacity:.55;cursor:default}
.right{display:flex;align-items:center;gap:1.2rem}
.offline .auto,.offline .del,.offline .openall{pointer-events:none;opacity:.3}
.empty{padding:1rem 1.1rem;color:var(--mut);font-size:.9rem}
@media (max-width:560px){.row{flex-direction:column;gap:.4rem}.side{flex-direction:row;align-items:center}}
</style></head><body data-port="$port" data-token="$(esc "$token")" data-list="$(esc "$list")">
<div class="shell"><div class="bar">
  <div><h1><span>webme</span> pages</h1><div class="proj">$proj</div></div>
  <div class="right"><div class="counts"><div><b id="n">$n</b>pages</div><div><b id="na">$nauto</b>autoopen</div></div>
  $( ((n)) && echo '<button class="openall" id="openall" type="button" title="Open every page on this list that is not open here yet, as tabs">Open All</button>')</div>
</div></div>
<main>
<div class="banner off">Controls offline: the webme server isn't running, so Autoopen and Delete can't save. It starts with the next Claude session, or run <code>python3 $(esc "$here")/webme-server.py &amp;</code></div>
<ul id="pages">
${rows:-<li class="empty">No pages yet. Ask Claude for one with "webme".</li>}
</ul>
</main>
<script>
const B = document.body.dataset, API = 'http://127.0.0.1:' + B.port;
// Relative times.
const now = Date.now() / 1000;
for (const r of document.querySelectorAll('a.row')) {
  const d = now - r.dataset.ts, m = Math.round(d / 60), h = Math.round(d / 3600), dd = Math.round(d / 86400);
  const e = r.querySelector('.ago');
  e.title = new Date(r.dataset.ts * 1000).toLocaleString();
  e.textContent = d < 60 ? 'just now' : m < 60 ? m + ' min ago' : h < 48 ? h + ' h ago' : dd + ' days ago';
  if (d < 900) r.classList.add('is-fresh');
}
// Refresh every 15 s, unless a delete is waiting for its second click or a request is running.
let busy = 0;
setInterval(() => { if (!busy && !document.querySelector('.del.armed')) location.reload(); }, 15000);
// Controls: talk to webme-server.py.
const offline = () => document.body.classList.add('offline');
// Tell the server this index is open (so show.sh doesn't open a second one), and when it closes.
const me = JSON.stringify({ path: decodeURIComponent(location.pathname) });
fetch(API + '/page-seen', { method: 'POST', headers: { 'Content-Type': 'text/plain' }, body: me })
  .then(r => r.ok || offline()).catch(offline);
addEventListener('pagehide', () => navigator.sendBeacon(API + '/page-bye', new Blob([me], { type: 'text/plain' })));
if (!B.token) offline();
async function post(path, page, extra) {
  busy++;
  try {
    const r = await fetch(API + path, { method: 'POST', headers: { 'Content-Type': 'text/plain' },
      body: JSON.stringify({ token: B.token, list: B.list, path: page, ...extra }) });
    if (!r.ok) throw new Error((await r.json().catch(() => ({}))).error || r.status);
    return true;
  } catch (e) { if (e instanceof TypeError) offline(); console.warn('webme:', e.message); return false; }
  finally { busy--; }
}
const count = () => {
  document.getElementById('n').textContent = document.querySelectorAll('li[data-path]:not(.gone)').length;
  document.getElementById('na').textContent = document.querySelectorAll('li[data-path]:not(.gone) .auto input:checked').length;
};
const oa = document.getElementById('openall');
if (oa) oa.addEventListener('click', async () => {
  oa.disabled = true; oa.textContent = 'Opening…';
  await post('/open-all', '');
  setTimeout(() => { oa.disabled = false; oa.textContent = 'Open All'; }, 3000);
});
for (const li of document.querySelectorAll('li[data-path]')) {
  const box = li.querySelector('.auto input'), del = li.querySelector('.del');
  box.addEventListener('change', async () => {
    const on = box.checked;
    li.classList.toggle('noauto', !on); li.querySelector('a.row').dataset.auto = on ? 1 : 0; count();
    if (!await post('/autoopen', li.dataset.path, { on })) { box.checked = !on; li.classList.toggle('noauto', on); count(); }
  });
  let timer;
  del.addEventListener('click', async () => {
    if (!del.classList.contains('armed')) {
      del.classList.add('armed');
      timer = setTimeout(() => del.classList.remove('armed'), 4000);
      return;
    }
    clearTimeout(timer); del.classList.remove('armed');
    if (await post('/delete', li.dataset.path)) { li.classList.add('gone'); count(); setTimeout(() => location.reload(), 300); }
  });
}
</script>
</body></html>
EOF
printf '%s\n' "$out"
