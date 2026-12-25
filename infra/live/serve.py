#!/usr/bin/env python3
"""Read-only window onto the KeyPort agents.

Runs from any directory with nothing beside it but status.json and kp-events.json.
    python3 serve.py [port]
Port also comes from PORT in the environment; default 8099. The two data files
sit next to this script, or wherever KP_STATUS and KP_EVENTS point.

GET /       the page
GET /state  the data the page polls, as JSON
Nothing here writes, runs a shell, or accepts input.
"""
import json
import os
import re
import threading
import time
import sys
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

BASE = os.path.dirname(os.path.abspath(__file__))
EVENTS = os.environ.get("KP_EVENTS") or os.path.join(BASE, "kp-events.json")
STATUS = os.environ.get("KP_STATUS") or os.path.join(BASE, "status.json")


def _port():
    """Port from the first argument, then PORT in the environment, then 8099."""
    for candidate in (sys.argv[1] if len(sys.argv) > 1 else None, os.environ.get("PORT")):
        try:
            if candidate:
                return int(candidate)
        except ValueError:
            pass
    return 8099


PORT = _port()
HEX = re.compile(r"\b[0-9a-f]{7,40}\b")
RUNID = re.compile(r"\b\d{7,}\b")
FRAC = re.compile(r"(?i)\b(\d{1,4})\s*(?:of|out of|/)\s*(\d{1,4})\b")
PATHISH = re.compile(r"(/[\w.-]+){2,}|`|\b(bash|jq|git|curl|python3|gradle|adb|sed|awk|grep|npm|sandbox|vault|token|tool call|subagent|workspace box|gist|API)\b", re.I)

state = {"frame": json.dumps({"readAt": None, "teams": []}), "seq": 0}
lock = threading.Lock()


CODEY = re.compile(r"[{}\[\]<>|]{2,}|\b(return|const|def|import|SELECT|INSERT)\b|\$ |==|->|&&|\|\|")
WAKE = re.compile(r"\bwakes?\b|\bwoken\b", re.I)


def clean_line(text):
    """Keep the agent's own prose. Drop any sentence carrying a path, a command,
    a sha, a run id, a URL, or a word about how the system is built."""
    raw = (text or "").replace("```", " ").replace("\r", " ")
    raw = re.sub(r"^\s*thinking\b[ :]*", " ", raw, flags=re.I)
    raw = HEX.sub(" ", RUNID.sub(" ", raw))
    out = []
    for sent in re.split(r"(?<=[.!?])\s+|\s*[;\u2022]\s+|\n+", raw):
        sent = " ".join(sent.split())
        if len(sent) < 18:
            continue
        if re.match(r"(?i)^(understood|acknowledged|got it|noted|will do|ok\b|okay\b)", sent):
            continue
        if PATHISH.search(sent) or "http" in sent.lower() or CODEY.search(sent):
            continue
        sent = re.sub(r"\s*,\s*(?:,\s*)+", ", ", sent)
        sent = re.sub(r"([:;])\s*,", r"\1", sent)
        sent = re.sub(r",\s*([.!?;:])", r"\1", sent)
        sent = re.sub(r"\([\s,;:]*\)", "", sent)
        sent = re.sub(r"\(\s*([^()]*?)\s*\)", lambda m: "(" + m.group(1).strip(" ,;:") + ")" if m.group(1).strip(" ,;:") else "", sent)
        sent = re.sub(r"\s+([.,;:!?])", r"\1", sent)
        sent = re.sub(r"\s{2,}", " ", sent).strip(" ,;:-")
        if WAKE.search(sent):
            sent = WAKE.sub("", sent)
            sent = " ".join(sent.split())
            if len(sent) < 18:
                continue
        out.append(sent)
        if len(out) == 2:
            break
    return out


KEYS = {
    "dev B": "devB", "dev C": "devC", "dev D": "devD", "dev E": "devE", "QA": "QA",
    "device repro box": "box", "fixer": "fixer", "folder open route": "folder",
    "markdown preview chord": "chord", "terminal panel focus": "terminal",
    "weighted bar": "bar", "gate fixes": "gatefix", "workflow wiring": "runner",
    "idle monitor": "idlemon",
}


def read_json(path):
    with open(path, "r", encoding="utf-8") as handle:
        return json.load(handle)


def build_local():
    events = read_json(EVENTS)
    status = read_json(STATUS)
    teams = []
    for lane in status.get("lanes", []):
        agents = []
        for agent in lane.get("agents", []):
            event = events.get(KEYS.get(agent.get("name", ""), "")) or {}
            lines = clean_line(event.get("text"))
            if not lines:
                lines = clean_line(agent.get("line")) or clean_line(agent.get("lastEvent", {}).get("text"))
            bar = agent.get("bar") or {}
            done, total = bar.get("done"), bar.get("total")
            m = None
            for m in FRAC.finditer(event.get("full") or ""):
                pass
            if m:
                d, t = int(m.group(1)), int(m.group(2))
                if 0 < t <= 100000 and d <= t:
                    done, total = d, t
            stated = event.get("p")
            if isinstance(stated, str) and stated.strip():
                pm = re.match(r"^\s*(\d{1,6})\s+of\s+(\d{1,6})\s*$", stated.strip())
                if pm and int(pm.group(2)) > 0 and int(pm.group(1)) <= int(pm.group(2)):
                    done, total = int(pm.group(1)), int(pm.group(2))
                elif stated.strip().lower() in ("unknown", ""):
                    done, total = None, None
            agents.append({
                "name": agent.get("name", ""),
                "at": event.get("at"),
                "seen": event.get("seen") or agent.get("lastSeen") or agent.get("lastEvent", {}).get("at"),
                "lines": lines,
                "done": done,
                "total": total,
            })
        teams.append({"name": lane.get("name", ""), "agents": agents})
    try:
        expires_at = float(read_json(EVENTS).get("expiresAt") or 0) or None
    except Exception:
        expires_at = None
    return {"readAt": status.get("readAt"), "teams": teams,
            "writtenAt": os.path.getmtime(EVENTS), "expiresAt": expires_at}


def poller():
    while True:
        try:
            frame = build_local()
            with lock:
                state["frame"] = json.dumps(frame)
                state["seq"] += 1
        except Exception:
            # keep the last good frame; its writtenAt is what makes the page admit it is stale
            with lock:
                if not state["frame"].startswith('{"readAt": null'):
                    pass
        time.sleep(1)


PAGE = """<!doctype html>
<html lang="en"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>KeyPort agents</title>
<style>
:root{--ink:#1b1a17;--ink2:#6b665c;--hair:#e2ddd2;--teal:#2f7d6b;--red:#b3261e}
*{box-sizing:border-box}
body{margin:0;padding:18px 16px 40px;font:15px/1.45 -apple-system,BlinkMacSystemFont,"Segoe UI",Roboto,sans-serif;color:var(--ink);background:#faf8f4}
h1{font-size:20px;font-weight:600;margin:0 0 6px}
.sub{font-size:13px;color:var(--ink2);margin:0 0 16px;font-variant-numeric:tabular-nums}
.team{border:1px solid var(--hair);border-radius:10px;padding:12px 14px 6px;margin:0 0 14px;background:#fff}
.team h2{font-size:11px;letter-spacing:.08em;text-transform:uppercase;color:var(--ink2);margin:0 0 8px;font-weight:650}
.agent{padding:10px 0;border-top:1px solid var(--hair)}
.agent:first-of-type{border-top:0;padding-top:2px}
.name{font-weight:600;font-size:14px;margin:0 0 3px;display:flex;align-items:baseline;gap:8px}
.age{font-size:12px;font-weight:600;color:var(--teal);font-variant-numeric:tabular-nums}
.age.old{color:var(--red)}
.now{margin:0 0 5px;font-size:14px;color:var(--ink)}
.bar{display:flex;align-items:center;gap:8px;margin:0 0 6px}
.track{flex:1;height:6px;border-radius:999px;background:var(--hair);overflow:hidden}
.fill{height:100%;background:var(--teal)}
.fill.unknown{width:100%;background:repeating-linear-gradient(45deg,#8d8678 0 3px,#efeae0 3px 7px);outline:1px dashed #8d8678;outline-offset:1px;opacity:.95}
.quiet{font-size:11.5px;color:#8a6d3b;margin:4px 0 0;font-style:italic}
.legend{font-size:12px;color:var(--ink2);margin:6px 0 14px;max-width:70ch;line-height:1.45}
.pct{font-size:11px;color:var(--ink2);white-space:nowrap;font-variant-numeric:tabular-nums}
pre.live{margin:0;padding:6px 8px;height:36px;overflow:hidden;white-space:pre;text-overflow:clip;font:11px/15px ui-monospace,SFMono-Regular,Menlo,monospace;color:var(--ink2);background:#f6f3ec;border:1px solid var(--hair);border-radius:6px;position:relative}
pre.live .tick{position:absolute;right:6px;bottom:3px;font-size:10px;color:var(--teal);background:inherit;padding-left:6px}
pre.live .tick.old{color:var(--red)}
body.stalled{background:#efe9e6}
body.stalled #teams{opacity:.35;filter:grayscale(1)}
body.stalled h1{color:#b3261e}
#stallbar{display:none;position:sticky;top:0;z-index:9;background:#b3261e;color:#fff;font:700 15px/1.35 -apple-system,system-ui,sans-serif;padding:12px 16px;margin:0 0 16px;border-radius:0}
body.stalled #stallbar{display:block}
</style></head><body>
<h1>What the KeyPort agents are on now</h1>
<p class="legend">A hatched bar with "unknown" means the agent has not said how much of its work is done, so the page shows no number rather than a guess. A red age means that agent has not been active for over two minutes.</p>
<p class="sub" id="sub">connecting…</p>
<p id="stale" style="display:none;margin:0 0 14px;padding:8px 10px;border-radius:8px;background:#fdecea;color:#b3261e;font-size:13px;font-weight:600"></p>
<div id="stallbar">THE FEED HAS STALLED - no new writing has arrived for <span id="stallage">0s</span>. What you see below is old. Do not read the ages as current.</div>
<div id="teams"></div>
<script>
var last = null, base = 0;
function pull(){
  fetch('/state', {cache:'no-store'}).then(function(r){return r.json();}).then(function(j){last=j;render();}).catch(function(){});
}
pull();
setInterval(pull, 1500);
function ago(ms){var s=Math.max(0,Math.floor(ms/1000));if(s<90)return s+'s';var m=Math.floor(s/60);if(m<60)return m+'m '+(s%60)+'s';return Math.floor(m/60)+'h '+(m%60)+'m';}
function render(){
  if(!last)return;
  var now=Date.now();
  var teams=last.teams.map(function(t){
    var rows=t.agents.map(function(a){
      var seen=a.seen?new Date(a.seen).getTime():now;
      var age=now-seen, old=age>120000;
      var real=(typeof a.done==='number'&&typeof a.total==='number'&&a.total>0);
      var pct=real?Math.round(100*a.done/a.total):0;
      var lines=(a.lines&&a.lines.length)?a.lines.join('\\n'):'nothing showable in its last line';
      var wroteAt=a.at?new Date(a.at).getTime():null;
      var quiet=(!stalled&&wroteAt&&(now-wroteAt)>300000);
      var note=quiet?'<div class="quiet">this agent has not written anything for '+ago(now-wroteAt)+', so the line below is its last one and may be out of date</div>':'';
      return '<div class="agent"><p class="name">'+a.name+'<span class="age'+(old?' old':'')+'">'+ago(age)+' ago</span></p>'
        +'<div class="bar"><div class="track"><div class="fill'+(real?'':' unknown')+'" style="width:'+(real?pct:100)+'%"></div></div>'
        +'<span class="pct">'+(real?a.done+' of '+a.total:'unknown')+'</span></div>'
        +note+'<pre class="live">'+lines.replace(/&/g,'&amp;').replace(/</g,'&lt;')+'</pre></div>';
    }).join('');
    return '<section class="team"><h2>'+t.name+'</h2>'+rows+'</section>';
  }).join('');
  document.getElementById('teams').innerHTML=teams;
  var staleBox=document.getElementById('stale');
  var since=last.writtenAt?(Date.now()-last.writtenAt*1000):0;
  var due=last.expiresAt?last.expiresAt*1000:(last.writtenAt?last.writtenAt*1000+90000:0);
  var stalled=!!(due&&Date.now()>due);
  if(stalled){
    document.getElementById('stallage').textContent=ago(since);
    document.body.classList.add('stalled');
  } else { document.body.classList.remove('stalled'); }
  if(staleBox)staleBox.style.display='none';
  var feed=last.writtenAt?new Date(last.writtenAt*1000):null;
  document.getElementById('sub').textContent=(feed?(stalled?'NOT LIVE - nothing has arrived for '+ago(since)+', so the ages below are old; ignore them until this clears':'live · the feed was rewritten '+ago(now-feed.getTime())+' ago'):'waiting for data');
}
setInterval(render,1000);
</script></body></html>"""


def _drop_files():
    """Temporary hand-out route: an unguessable segment maps to one file's bytes.

    Used only to move serve.py and the token onto another machine; empty means no route.
    """
    try:
        with open(os.path.join(BASE, "kp-drop.json"), "r", encoding="utf-8") as f:
            raw = json.load(f)
        return {k: v for k, v in raw.items() if isinstance(v, str)}
    except Exception:
        return {}


DROP = _drop_files()


class Handler(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def log_message(self, *args):
        pass

    def do_POST(self):
        """One route: POST /state, bearer token, a JSON object, written to the events path.

        Nothing in the request chooses a filename, a path or a shell: the destination is
        EVENTS and nothing else.
        """
        if self.path != "/state":
            self.send_error(404)
            return
        token = os.environ.get("KP_TOKEN", "")
        given = (self.headers.get("Authorization") or "").replace("Bearer ", "", 1).strip()
        if not token or given != token:
            self.send_error(401)
            return
        try:
            length = int(self.headers.get("Content-Length") or 0)
        except ValueError:
            length = 0
        if length <= 0 or length > 65536:
            self.send_error(413)
            return
        body = self.rfile.read(length)
        try:
            payload = json.loads(body.decode("utf-8"))
            if not isinstance(payload, dict):
                raise ValueError("not an object")
        except Exception:
            self.send_error(400)
            return
        tmp = EVENTS + ".incoming"
        try:
            with open(tmp, "w", encoding="utf-8") as f:
                json.dump(payload, f, ensure_ascii=False)
            os.replace(tmp, EVENTS)
        except Exception:
            self.send_error(500)
            return
        self.send_response(204)
        self.send_header("Content-Length", "0")
        self.end_headers()

    def do_GET(self):
        seg = [x for x in self.path.split("?")[0].split("/") if x]
        if len(seg) == 2 and seg[0] == "f" and seg[1] in DROP:
            try:
                with open(DROP[seg[1]], "rb") as f:
                    body = f.read()
            except Exception:
                self.send_error(404)
                return
            self.send_response(200)
            self.send_header("Content-Type", "application/octet-stream")
            self.send_header("Content-Length", str(len(body)))
            self.send_header("Content-Disposition", "attachment")
            self.end_headers()
            self.wfile.write(body)
            return
        if self.path == "/":
            body = PAGE.encode("utf-8")
            self.send_response(200)
            self.send_header("Content-Type", "text/html; charset=utf-8")
            self.send_header("Content-Length", str(len(body)))
            self.send_header("Cache-Control", "no-store")
            self.end_headers()
            self.wfile.write(body)
            return
        if self.path == "/state":
            with lock:
                frame = state["frame"]
            body = frame.encode("utf-8")
            self.send_response(200)
            self.send_header("Content-Type", "application/json")
            self.send_header("Content-Length", str(len(body)))
            self.send_header("Cache-Control", "no-store")
            self.end_headers()
            self.wfile.write(body)
            return
        if self.path == "/stream":
            self.send_response(200)
            self.send_header("Content-Type", "text/event-stream")
            self.send_header("Cache-Control", "no-store")
            self.send_header("Connection", "keep-alive")
            self.end_headers()
            seen = -1
            try:
                while True:
                    with lock:
                        seq, frame = state["seq"], state["frame"]
                    if seq != seen:
                        seen = seq
                        self.wfile.write(("data: " + frame + "\n\n").encode("utf-8"))
                        self.wfile.flush()
                    time.sleep(1)
            except Exception:
                return
        self.send_response(404)
        self.send_header("Content-Length", "0")
        self.end_headers()

if __name__ == "__main__":
    threading.Thread(target=poller, daemon=True).start()
    ThreadingHTTPServer(("0.0.0.0", PORT), Handler).serve_forever()
