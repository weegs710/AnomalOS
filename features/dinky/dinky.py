#!/usr/bin/env python3
"""dinky -- shrink video to 720p av1 + english opus 128k stereo + english srt.

audio and subs always get stripped to english-only (opus stereo / srt) -- jap dubs,
commentary tracks, ass/image/foreign subs all get dropped. that shit's cheap and barely
moves the needle on bloat.

video's the expensive part, so it only gets re-encoded to av1 when a sample-probe says it'll
actually come out smaller -- a few short slices get encoded at the real settings, their bitrate
extrapolated to full runtime, and compared to the source. already-lean rips just get their video
copied. and a keep-smaller net throws out anything that ends up bigger than the source anyway.

usage: dinky.py <file|dir>
"""

import json
import os
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

# the arr pipeline service has no home, so it points this at its work dir
DINKY_DIR = Path(os.environ.get("DINKY_OUT") or Path.home() / "Videos/dinky")
VIDEO_EXTS = {".mkv", ".mp4", ".avi", ".m4v", ".mov", ".webm", ".m2ts", ".ts"}
# only text subs survive -- ass/image force jellyfin into a burn-in transcode that red-tints av1
TEXT_SUBS = {"subrip", "mov_text", "webvtt", "text"}

PRESET = "6"
CRF = "28"
OPUS_BR = "128k"
SAMPLE_LEN = 60
SAMPLE_POINTS = [0.25, 0.5, 0.75]
DECIDE_MARGIN = 0.90
SHORT_FILE = 180             # too short to be worth sampling; just encode, the net catches bloat
SAMPLE_TIMEOUT = 300         # don't let an svt-av1 sample hang wedge the whole run

VIDEO_ENC = ["-c:v", "libsvtav1", "-preset", PRESET, "-crf", CRF,
             "-pix_fmt", "yuv420p10le", "-vf", "scale=-2:720"]

CACHE = DINKY_DIR / ".dinky-skip.json"
CACHE_VERSION = 1  # bump to invalidate every cached verdict when the decision logic changes

FFMPEG = None
FFPROBE = None


def load_cache():
    try:
        d = json.loads(CACHE.read_text())
        return d if d.get("_v") == CACHE_VERSION else {"_v": CACHE_VERSION}
    except Exception:
        return {"_v": CACHE_VERSION}


def save_cache(cache):
    DINKY_DIR.mkdir(parents=True, exist_ok=True)
    CACHE.write_text(json.dumps(cache))


def resolve_ff():
    global FFMPEG, FFPROBE
    FFMPEG, FFPROBE = shutil.which("ffmpeg"), shutil.which("ffprobe")
    if not (FFMPEG and FFPROBE):
        print("ffmpeg/ffprobe not on PATH"); sys.exit(1)


def output_path(stem):
    return DINKY_DIR / f"{stem}.mkv"


def probe(path):
    stem = path.stem
    r = subprocess.run([FFPROBE, "-v", "quiet", "-print_format", "json",
                        "-show_streams", "-show_format", str(path)],
                       capture_output=True, text=True)
    base = {"path": path, "stem": stem, "valid": False, "skip": True, "output": output_path(stem)}
    if r.returncode != 0:
        return {**base, "reason": "probe failed"}
    d = json.loads(r.stdout)
    streams = d.get("streams", [])
    video = [s for s in streams if s["codec_type"] == "video"]
    if not video:
        return {**base, "reason": "no video stream"}
    v = video[0]
    height = int(v.get("height") or 0)
    duration = float(d.get("format", {}).get("duration") or 0)
    size = path.stat().st_size

    # prefer the first english-tagged track -- foreign rips put the dub on track 0, ahead of the eng original
    audios = [s for s in streams if s["codec_type"] == "audio"]
    eng = [i for i, s in enumerate(audios) if (s.get("tags", {}).get("language") == "eng")]
    audio_index = eng[0] if eng else (0 if audios else None)
    a = audios[audio_index] if audio_index is not None else None
    audio_ch = int((a or {}).get("channels") or 0)
    audio_lang = (a or {}).get("tags", {}).get("language", "und") if a else "none"
    audio_downmix = audio_ch > 2  # multichannel gets opus'd to stereo; already-stereo just gets copied

    subs = [s for s in streams if s["codec_type"] == "subtitle"]
    keep_subs = [i for i, s in enumerate(subs)
                 if s.get("codec_name") in TEXT_SUBS
                 and s.get("tags", {}).get("language", "und") in ("eng", "und")]
    subs_to_drop = len(subs) > len(keep_subs)

    # anything that drops a track or downmixes is worth doing even if size-neutral (playability)
    playability_fix = subs_to_drop or len(audios) > 1 or audio_downmix

    # scaling down forces a re-encode, so av1<=720p is the only video we can copy outright
    video_copy_trivial = (v.get("codec_name") == "av1" and 0 < height <= 720)
    all_ok = video_copy_trivial and not playability_fix
    out = output_path(stem)

    return {
        "path": path, "stem": stem, "valid": True,
        "skip": all_ok or out.exists(),
        "reason": ("already target" if all_ok else "output exists" if out.exists() else None),
        "video_codec": v.get("codec_name"), "width": int(v.get("width") or 0), "height": height,
        "duration": duration, "size": size,
        "audio_index": audio_index or 0, "audio_lang": audio_lang,
        "audio_layout": (a or {}).get("channel_layout", "none") if a else "none",
        "audio_downmix": audio_downmix, "playability_fix": playability_fix,
        "keep_subs": keep_subs, "n_subs": len(subs),
        "video_copy_trivial": video_copy_trivial,
        "output": out,
    }


def run_ff(args, timeout=None):
    return subprocess.run([FFMPEG, "-hide_banner", "-loglevel", "error", *args],
                          capture_output=True, text=True, timeout=timeout)


def sample_bitrate(path, duration):
    brs = []
    for p in SAMPLE_POINTS:
        t = int(duration * p)
        with tempfile.NamedTemporaryFile(suffix=".mkv", delete=False) as tf:
            tmp = tf.name
        try:
            r = run_ff(["-ss", str(t), "-i", str(path), "-t", str(SAMPLE_LEN),
                        "-map", "0:v:0", "-an", "-sn", *VIDEO_ENC, "-y", tmp],
                       timeout=SAMPLE_TIMEOUT)
            sz = Path(tmp).stat().st_size if Path(tmp).exists() else 0
            if r.returncode == 0 and sz > 0:
                brs.append(sz * 8 / SAMPLE_LEN)
        except subprocess.TimeoutExpired:
            pass
        finally:
            Path(tmp).unlink(missing_ok=True)
    return sum(brs) / len(brs) if brs else 0


def build_args(job, video_mode, audio_mode):
    sub_maps = []
    for i in job["keep_subs"]:
        sub_maps += ["-map", f"0:s:{i}"]
    sub_codec = ["-c:s", "srt"] if job["keep_subs"] else []
    video_args = ["-c:v", "copy"] if video_mode == "copy" else VIDEO_ENC
    audio_args = ["-c:a", "copy"] if audio_mode == "copy" else ["-c:a", "libopus", "-b:a", OPUS_BR, "-ac", "2"]
    # opus re-encode drops the language tag, so carry it over explicitly
    lang = job.get("audio_lang")
    meta = ["-metadata:s:a:0", f"language={lang}"] if lang and lang not in ("none", "und") else []
    return ["-fflags", "+genpts", "-i", str(job["path"]),
            "-map", "0:v:0", "-map", f"0:a:{job['audio_index']}",
            *sub_maps, *video_args, *audio_args, *sub_codec, *meta, "-y", str(job["output"])]


def decide_video(job):
    if job["video_copy_trivial"]:
        return "copy", "already av1<=720p"
    if job["duration"] < SHORT_FILE:
        return "encode", "short file"
    br = sample_bitrate(job["path"], job["duration"])
    if br <= 0:
        return "encode", "sample failed"
    est = br * job["duration"] / 8 + 128000 * job["duration"] / 8
    note = f"~{br/1000:.0f}kbps -> est {est/1e9:.2f}G vs src {job['size']/1e9:.2f}G ({est/job['size']*100:.0f}%)"
    return ("encode" if est < job["size"] * DECIDE_MARGIN else "copy"), note


def process(job):
    """Returns 'skip' (cacheable), 'done', or 'fail'."""
    print(f"  -> {job['stem']}")
    mode, note = decide_video(job)
    # video not worth re-encoding and nothing to strip -- leave it alone
    if mode == "copy" and not job["playability_fix"]:
        print(f"     skip -- nothing to gain [{note}]")
        return "skip"
    audio_mode = "opus" if job["audio_downmix"] else "copy"
    print(f"     video: {mode.upper()}  [{note}]")
    r = run_ff(build_args(job, mode, audio_mode))
    if r.returncode != 0:
        print(f"     FAILED: {r.stderr.strip().splitlines()[-1] if r.stderr.strip() else '?'}")
        job["output"].unlink(missing_ok=True)
        return "fail"
    # the sample estimate can overshoot -- a re-encode that came out bigger falls back to a video copy
    if mode == "encode" and job["output"].stat().st_size >= job["size"]:
        print("     re-encode overshot -> falling back to video-copy")
        r = run_ff(build_args(job, "copy", audio_mode))
        if r.returncode != 0:
            print("     FALLBACK FAILED"); job["output"].unlink(missing_ok=True); return "fail"
    if job["output"].stat().st_size >= job["size"]:
        print("     no benefit -- skipped"); job["output"].unlink(missing_ok=True); return "skip"
    out_sz = job["output"].stat().st_size
    print(f"     done -> {out_sz/1e9:.2f}G ({out_sz/job['size']*100:.0f}% of src)")
    return "done"


def handle(job):
    """Turn a probed job into an outcome: 'skip' (cache it), 'pending', 'done', or 'fail'."""
    if not job["valid"]:
        print(f"  bad: {job['stem'][:60]} ({job.get('reason')})")
        return "fail"
    if job["skip"]:
        # at-target is a real skip worth caching; a pending output isn't (it's waiting on import)
        return "skip" if job.get("reason") == "already target" else "pending"
    return process(job)


def main():
    if len(sys.argv) != 2:
        print(__doc__); sys.exit(1)
    inp = Path(sys.argv[1])
    if not inp.exists():
        print(f"not found: {inp}"); sys.exit(1)
    resolve_ff()
    DINKY_DIR.mkdir(parents=True, exist_ok=True)

    if inp.is_dir():
        files = sorted(f for f in inp.rglob("*") if f.suffix.lower() in VIDEO_EXTS)
    else:
        files = [inp]
    if not files:
        print("no video files found"); return

    cache = load_cache()
    stats = {"cached": 0, "skipped": 0, "pending": 0, "done": 0, "failed": 0}
    print(f"{len(files)} files -> {DINKY_DIR}\n")
    for f in files:
        stt = f.stat()
        key, sig = str(f), [stt.st_size, int(stt.st_mtime)]
        if cache.get(key) == sig:  # unchanged since a prior skip verdict -- don't even probe
            stats["cached"] += 1
            continue
        outcome = handle(probe(f))
        stats[{"skip": "skipped", "pending": "pending", "done": "done", "fail": "failed"}[outcome]] += 1
        if outcome == "skip":
            cache[key] = sig
        elif key in cache:
            del cache[key]  # changed and no longer a skip -- drop the stale verdict
    save_cache(cache)
    print(f"\ndone -- {stats['done']} converted, {stats['skipped']} skipped, "
          f"{stats['cached']} cached-skip, {stats['pending']} pending, {stats['failed']} failed")


if __name__ == "__main__":
    main()
