#!/usr/bin/env python3
"""dinky-arr -- run every sonarr/radarr library file through dinky and swap the result in, never losing a file.

Queue is the library itself, biggest file first. Per file: dinky it, validate the output, hardlink the original
into the work dir's backup/, ManualImport the output by explicit id, prove the new file landed, then drop the
backup. A journal records the in-flight file so a crash, reboot or stop is recovered on the next start.

usage: dinky-arr [--dry-run] [--until HH:MM] [--limit N] [--app sonarr|radarr ...]
keys: $CREDENTIALS_DIRECTORY/{sonarr,radarr}, else SONARR_API_KEY / RADARR_API_KEY. never printed.
"""
import argparse
import datetime
import fcntl
import json
import os
import re
import shutil
import signal
import subprocess
import sys
import time
import urllib.error
import urllib.parse
import urllib.request
from pathlib import Path

APPS = {"sonarr": "http://localhost:8989/api/v3", "radarr": "http://localhost:7878/api/v3"}
WORK = Path(os.environ.get("DINKY_WORK") or "/mnt/media/.dinky-work")
OUT = WORK / "out"
BACKUP = WORK / "backup"
JOURNAL = WORK / "journal.json"
HELD = WORK / "held.json"
STAGE = Path("/mnt/media/torrents/dinky")
VIDEO_EXTS = {".mkv", ".mp4", ".avi", ".m4v", ".mov", ".webm", ".m2ts", ".ts"}
DUR_TOLERANCE = 2.0
tag_re = re.compile(r"\s*\[.*")

STOP = False
CHILD = None


class Stop(Exception):
    pass


def log(msg):
    print(msg, flush=True)


def key(app):
    cred = os.environ.get("CREDENTIALS_DIRECTORY")
    if cred and (Path(cred) / app).exists():
        return (Path(cred) / app).read_text().strip()
    k = os.environ.get(f"{app.upper()}_API_KEY")
    if not k:
        sys.exit(f"no {app} key: neither a credential nor {app.upper()}_API_KEY")
    return k


def api(app, method, path, data=None, params=None):
    url = APPS[app] + path + ("?" + urllib.parse.urlencode(params) if params else "")
    body = json.dumps(data).encode() if data is not None else None
    # Bearer keeps the key out of URLs and tracebacks
    req = urllib.request.Request(url, data=body, method=method,
                                 headers={"Authorization": f"Bearer {key(app)}", "Content-Type": "application/json"})
    try:
        with urllib.request.urlopen(req, timeout=120) as r:
            raw = r.read()
    except urllib.error.HTTPError as e:
        raise Stop(f"{app} {method} {path} -> HTTP {e.code}")
    return json.loads(raw) if raw else None


def read_json(p, default):
    try:
        return json.loads(p.read_text())
    except FileNotFoundError:
        return default


def write_json(p, obj):
    tmp = p.with_suffix(".tmp")
    tmp.write_text(json.dumps(obj, indent=1))
    os.replace(tmp, p)


def sig(p):
    st = p.stat()
    return [st.st_size, int(st.st_mtime)]


def gb(n):
    return f"{n / 1e9:.2f}G"


def probe(f):
    r = subprocess.run(["ffprobe", "-v", "error", "-show_entries", "format=duration:stream=codec_type,codec_name,height",
                        "-of", "json", str(f)], capture_output=True, text=True, stdin=subprocess.DEVNULL)
    if r.returncode != 0:
        raise Stop(f"ffprobe failed on {f}: {r.stderr.strip()[:200]}")
    j = json.loads(r.stdout)
    v = next((s for s in j["streams"] if s["codec_type"] == "video"), {})
    return float(j["format"].get("duration") or 0), v.get("codec_name"), int(v.get("height") or 0)


def tail_errors(f):
    """'' if the last 60s decode clean, else ffmpeg's exit code and stderr."""
    # source time base: rounding ms timestamps to frame ticks collides and fakes non-monotonic dts errors
    r = subprocess.run(["ffmpeg", "-nostdin", "-v", "error", "-sseof", "-60", "-i", str(f),
                        "-enc_time_base:v", "demux", "-f", "null", "-"], capture_output=True, text=True)
    err = r.stderr.strip()
    return f"ffmpeg exited {r.returncode}: {err}" if r.returncode or err else ""


# ---- queue --------------------------------------------------------------------------------------------------

def sonarr_items():
    items = []
    for s in api("sonarr", "GET", "/series"):
        files = api("sonarr", "GET", "/episodefile", params={"seriesId": s["id"]})
        if not files:
            continue
        eps = {}
        for e in api("sonarr", "GET", "/episode", params={"seriesId": s["id"]}):
            if e.get("episodeFileId"):
                eps.setdefault(e["episodeFileId"], []).append(e)
        for f in files:
            mine = sorted(eps.get(f["id"], []), key=lambda e: (e["seasonNumber"], e["episodeNumber"]))
            if not mine:
                continue
            codes = "+".join(f"S{e['seasonNumber']:02d}E{e['episodeNumber']:02d}" for e in mine)
            items.append({"app": "sonarr", "fileId": f["id"], "path": f["path"], "size": f["size"],
                          "added": f.get("dateAdded") or "", "seriesId": s["id"],
                          "episodeIds": [e["id"] for e in mine], "home": s["path"], "title": f"{s['title']} {codes}"})
    return items


def radarr_items():
    items = []
    for m in api("radarr", "GET", "/movie"):
        if not m.get("hasFile"):
            continue
        mf = m.get("movieFile") or next(iter(api("radarr", "GET", "/moviefile", params={"movieId": m["id"]})), None)
        if not mf:
            continue
        items.append({"app": "radarr", "fileId": mf["id"], "path": mf["path"], "size": mf["size"],
                      "added": mf.get("dateAdded") or "", "movieId": m["id"], "home": m["path"],
                      "title": f"{m['title']} ({m.get('year')})"})
    return items


def build_queue(apps):
    items = []
    if "sonarr" in apps:
        items += sonarr_items()
    if "radarr" in apps:
        items += radarr_items()
    items = [i for i in items if Path(i["path"]).suffix.lower() in VIDEO_EXTS]
    return sorted(items, key=lambda i: i["size"], reverse=True)


def dinky_cache():
    c = read_json(OUT / ".dinky-skip.json", {})
    return {k: v for k, v in c.items() if k != "_v"}


# ---- arr state ----------------------------------------------------------------------------------------------

def current_file(it):
    """(fileId, path, size) the arr points at for this item now, or (0, None, 0)."""
    if it["app"] == "sonarr":
        ids = {api("sonarr", "GET", f"/episode/{e}").get("episodeFileId") or 0 for e in it["episodeIds"]}
        if len(ids) != 1 or 0 in ids:
            return (0, None, 0) if ids == {0} else (-1, f"episodes split across files {sorted(ids)}", 0)
        fid = ids.pop()
        f = api("sonarr", "GET", f"/episodefile/{fid}")
    else:
        m = api("radarr", "GET", f"/movie/{it['movieId']}")
        fid = (m.get("movieFile") or {}).get("id") or m.get("movieFileId") or 0
        if not m.get("hasFile") or not fid:
            return (0, None, 0)
        f = api("radarr", "GET", f"/moviefile/{fid}")
    return fid, f["path"], f["size"]


def wait_command(app, cid, timeout=900):
    deadline = time.time() + timeout
    while time.time() < deadline:
        c = api(app, "GET", f"/command/{cid}")
        st = str(c.get("status", "")).lower()
        if st in ("completed", "failed", "aborted", "cancelled", "orphaned"):
            return st, c.get("message")
        time.sleep(3)
    raise Stop(f"{app} command {cid} still not finished after {timeout}s")


def web_quality(app, preview_q):
    """WEBDL quality object for a tagless preview at 720p/1080p, else the preview's own."""
    # a tagless encode previews as HDTV, under the profile's WEB 720p cutoff, so the arr re-grabs over it
    want = {720: 5, 1080: 3}.get(preview_q["quality"].get("resolution"))
    if not want:
        return preview_q
    q = next(d["quality"] for d in api(app, "GET", "/qualitydefinition") if d["quality"]["id"] == want)
    return {**preview_q, "quality": q}


def import_payload(it, path, retag=False):
    app = it["app"]
    # radarr ignores folder when movieId is set, so the preview scans the folder alone
    preview = api(app, "GET", "/manualimport", params={"folder": str(path.parent), "filterExistingFiles": "false"})
    p = next((x for x in preview if Path(x["path"]) == path), None)
    if not p:
        raise Stop(f"{app} preview did not list {path}")
    q = web_quality(app, p["quality"]) if retag else p["quality"]
    f = {"path": str(path), "quality": q, "languages": p.get("languages") or [],
         "releaseGroup": p.get("releaseGroup") or ""}
    if app == "sonarr":
        f |= {"seriesId": it["seriesId"], "episodeIds": it["episodeIds"]}
    else:
        f |= {"movieId": it["movieId"]}
    return f


def import_file(it, path, f=None):
    app = it["app"]
    f = f or import_payload(it, path)
    cmd = api(app, "POST", "/command", {"name": "ManualImport", "importMode": "move", "files": [f]})
    st, msg = wait_command(app, cmd["id"])
    if st != "completed":
        raise Stop(f"{app} ManualImport command {st}: {msg}")


def landed(it, want_size, not_id):
    """Prove the arr now points at a new file of want_size inside the item's folder; returns its path."""
    fid, path, size = current_file(it)
    if fid in (0, -1, not_id):
        raise Stop(f"{it['title']}: no new file after import (fileId={fid} {path or ''})")
    p = Path(path)
    if not str(p).startswith(it["home"].rstrip("/") + "/") or not p.exists():
        raise Stop(f"{it['title']}: new file is not in its folder: {p}")
    if p.stat().st_size != want_size or size != want_size:
        raise Stop(f"{it['title']}: new file size {p.stat().st_size} != expected {want_size}: {p}")
    return p


# ---- recovery -----------------------------------------------------------------------------------------------

def recover():
    for f in OUT.glob("*.mkv"):
        log(f"recovery: removing unfinished dinky output {f.name}")
        f.unlink()
    j = read_json(JOURNAL, None)
    if not j:
        stray = list(BACKUP.iterdir()) + ([p for p in STAGE.rglob("*") if p.is_file()] if STAGE.exists() else [])
        if stray:
            raise Stop("no journal but files are sitting in backup/staging, look at them by hand: "
                       + ", ".join(map(str, stray[:10])))
        return
    it = j["item"]
    stage = Path(j["stage"])
    if j["phase"] == "encoding":
        shutil.rmtree(stage, ignore_errors=True)
        JOURNAL.unlink()
        log(f"recovery: {it['title']} was mid-encode, nothing in the library was touched")
        return

    old, bak = Path(it["path"]), Path(j["backup"])
    staged, staged_size = Path(j["staged"]), j["staged_size"]
    fid, path, size = current_file(it)
    if fid == it["fileId"] and old.exists():
        outcome = "import never replaced the original, rolled back"
    elif fid not in (0, -1, it["fileId"]) and path and Path(path).exists() and size == staged_size:
        outcome = "import had landed, finished the cleanup"
    elif fid == 0 and not old.exists() and bak.exists():
        rstage = STAGE / it["app"] / f"restore-{it['fileId']}"
        rstage.mkdir(parents=True, exist_ok=True)
        rpath = rstage / old.name
        if not rpath.exists():
            os.link(bak, rpath)
        log(f"recovery: {it['title']} lost its file mid-swap, re-importing the original from backup")
        import_file(it, rpath)
        landed(it, bak.stat().st_size, 0)
        shutil.rmtree(rstage, ignore_errors=True)
        outcome = "original was gone, restored from backup"
    else:
        raise Stop(f"recovery: {it['title']} is in a state I won't guess at. arr fileId={fid} path={path} "
                   f"size={size}; original {old} exists={old.exists()}; backup {bak} exists={bak.exists()}; "
                   f"staged {staged} exists={staged.exists()}. journal left at {JOURNAL}")
    bak.unlink(missing_ok=True)
    shutil.rmtree(stage, ignore_errors=True)
    JOURNAL.unlink()
    log(f"recovery: {it['title']}: {outcome}")


# ---- one file -----------------------------------------------------------------------------------------------

def kill_child():
    if CHILD and CHILD.poll() is None:
        os.killpg(CHILD.pid, signal.SIGTERM)
        try:
            CHILD.wait(30)
        except subprocess.TimeoutExpired:
            os.killpg(CHILD.pid, signal.SIGKILL)
            CHILD.wait()


def on_term(signum, frame):
    global STOP
    STOP = True
    log("stop requested: an encode is dropped, a swap in progress finishes first")
    kill_child()


def do_item(it, held):
    global CHILD
    orig = Path(it["path"])
    log(f"\n== [{it['app']}] {it['title']}  {gb(orig.stat().st_size)}  added {it['added'][:10]}")
    if orig.stat().st_nlink > 1:
        # a torrent still holding the bytes means a swap frees nothing, so it waits for the torrent to go
        log(f"   skipped, still hardlinked elsewhere ({orig.stat().st_nlink} links), retried once that link is gone")
        return "skip"
    out = OUT / f"{orig.stem}.mkv"
    stage = STAGE / it["app"] / str(it["fileId"])
    write_json(JOURNAL, {"phase": "encoding", "item": it, "stage": str(stage)})

    CHILD = subprocess.Popen(["dinky", str(orig)], start_new_session=True,
                             env={**os.environ, "DINKY_OUT": str(OUT)})
    CHILD.wait()
    rc = CHILD.returncode
    CHILD = None
    if STOP:
        out.unlink(missing_ok=True)
        JOURNAL.unlink()
        return "stopped"
    if rc != 0 or not out.exists():
        JOURNAL.unlink()
        if rc != 0:
            held[str(orig)] = {"sig": sig(orig), "why": f"dinky exited {rc}"}
            write_json(HELD, held)
        return "skip"

    o_dur, _, _ = probe(orig)
    n_dur, n_codec, n_h = probe(out)
    if abs(n_dur - o_dur) > DUR_TOLERANCE:
        why = f"duration {n_dur:.1f}s vs {o_dur:.1f}s"
    else:
        tail = tail_errors(out)
        why = tail and f"bad tail, {tail}"
    if why:
        log(f"   dinky output failed validation, dropped and held: {why[:4000]}")
        out.unlink()
        JOURNAL.unlink()
        held[str(orig)] = {"sig": sig(orig), "why": why[:1000]}
        write_json(HELD, held)
        return "skip"

    stage.mkdir(parents=True, exist_ok=True)
    staged = stage / (tag_re.sub("", out.stem).rstrip() + ".mkv")
    shutil.move(str(out), staged)
    staged_size = staged.stat().st_size
    payload = import_payload(it, staged, retag=True)
    if payload["quality"]["quality"]["id"] == 0:
        # radarr previews a title it can't match from the filename alone, so it never reads the file's resolution
        why = f"{it['app']} previewed the encode as Unknown quality, not importing on a guess"
        log(f"   {why}, dropped and held")
        shutil.rmtree(stage, ignore_errors=True)
        JOURNAL.unlink()
        held[str(orig)] = {"sig": sig(orig), "why": why}
        write_json(HELD, held)
        return "skip"
    bak = BACKUP / f"{it['app']}-{it['fileId']}{orig.suffix}"
    write_json(JOURNAL, {"phase": "swapping", "item": it, "stage": str(stage), "staged": str(staged),
                         "staged_size": staged_size, "backup": str(bak)})
    os.link(orig, bak)
    if bak.stat().st_nlink != 2:
        raise Stop(f"backup link count is {bak.stat().st_nlink}, expected 2: {bak}")
    log(f"   dinky ok: {n_codec} {n_h}p {n_dur:.1f}s {gb(staged_size)}, backup linked, importing")

    import_file(it, staged, payload)
    new = landed(it, staged_size, it["fileId"])
    l_dur, _, _ = probe(new)
    if abs(l_dur - o_dur) > DUR_TOLERANCE:
        raise Stop(f"library file duration {l_dur:.1f}s vs original {o_dur:.1f}s: {new}")
    if bak.stat().st_nlink != 1:
        raise Stop(f"{it['app']} did not remove the old library file (backup links={bak.stat().st_nlink}): {orig}")

    bak.unlink()
    shutil.rmtree(stage, ignore_errors=True)
    JOURNAL.unlink()
    held.pop(str(orig), None)
    write_json(HELD, held)
    log(f"   imported -> {new.name}  freed {gb(it['size'] - staged_size)}")
    return "done"


# ---- main ---------------------------------------------------------------------------------------------------

def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--dry-run", action="store_true")
    ap.add_argument("--until", help="HH:MM local; no new file starts after it, the one in progress finishes")
    ap.add_argument("--limit", type=int, help="stop after N swaps")
    ap.add_argument("--app", nargs="+", choices=sorted(APPS), default=sorted(APPS))
    args = ap.parse_args()

    deadline = None
    if args.until:
        h, m = map(int, args.until.split(":"))
        deadline = datetime.datetime.now().replace(hour=h, minute=m, second=0, microsecond=0)
        if datetime.datetime.now() >= deadline:
            log(f"already past {args.until}, nothing to do")
            return

    try:
        held = read_json(HELD, {})
        if args.dry_run:
            j = read_json(JOURNAL, None)
            log(f"journal: {j['phase'] + ' ' + j['item']['title'] if j else 'clear'}")
            queue = build_queue(args.app)
            cache = dinky_cache()
            todo = [i for i in queue if cache.get(i["path"]) != sig(Path(i["path"]))]
            for a in args.app:
                n = [i for i in queue if i["app"] == a]
                log(f"{a}: {len(n)} files, {gb(sum(i['size'] for i in n))}")
            log(f"{len(queue) - len(todo)} already judged not worth it by dinky, {len(todo)} left to look at")
            for p, h in held.items():
                log(f"held ({h['why']}): {p}")
            for i in todo[:20]:
                log(f"  {i['added'][:10]}  {gb(i['size']):>7}  [{i['app']}] {i['title']}")
            log("\ndry run, nothing touched.")
            return

        for d in (OUT, BACKUP, WORK / "tmp"):
            d.mkdir(parents=True, exist_ok=True)
        lock = open(WORK / "lock", "w")
        try:
            fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except BlockingIOError:
            sys.exit("another dinky-arr run is active")
        signal.signal(signal.SIGTERM, on_term)
        signal.signal(signal.SIGINT, on_term)

        recover()
        queue = build_queue(args.app)
        cache = dinky_cache()
        held = {p: h for p, h in held.items() if Path(p).exists() and sig(Path(p)) == h["sig"]}

        queue = [i for i in queue if i["path"] not in held and cache.get(i["path"]) != sig(Path(i["path"]))]
        log(f"{len(queue)} files to look at, biggest first")
        done = skipped = 0
        for it in queue:
            if STOP or (deadline and datetime.datetime.now() >= deadline):
                break
            if args.limit and done >= args.limit:
                break
            if not Path(it["path"]).exists():
                continue
            res = do_item(it, held)
            done += res == "done"
            skipped += res == "skip"
            if res == "stopped":
                break
        log(f"\nfinished: {done} swapped, {skipped} skipped")
    except Stop as e:
        log(f"\nSTOPPED: {e}")
        log(f"nothing is deleted on a stop. an original mid-swap is safe as a link in {BACKUP}, "
            f"and the journal at {JOURNAL} says which file it is.")
        sys.exit(1)


if __name__ == "__main__":
    main()
