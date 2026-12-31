#!/usr/bin/env bash
# Sedona Trail Videos: the recipe for turning one of Adam's Antigravity A1 360
# drone flights into a finished SedonaPassport trail video.
#   - /usr/local/bin/trail-video: three steps of that recipe as one command
#     (shots: render camera moves from the 360 file, one at a time, and join
#     them; music: a draft bed from local MusicGen; project: voice lines plus a
#     HyperFrames project with title, stat chips, watermark and end card).
#   - a sedona-trail-videos skill: where the files are, the order of work, the
#     house look, and what was learned making the first one.
# Needs tools/hyperframes.sh (HyperFrames, Kokoro, MusicGen) and
# tools/video-editor.sh (reframe-360, video-finish). Python standard library
# only, so this installer costs nothing at startup.
# First video made with it: Chimney Rock, 2026-12-31 (1920x1080, 49 s).
set -euo pipefail

SKILLS="$HOME/.claude/skills"
log() { printf '[sedona-trail-videos-setup] %s\n' "$*"; }

# 1. The helper.
cat > /usr/local/bin/trail-video <<'PY'
#!/usr/bin/env python3
"""trail-video: build a Sedona trail video from a 360 drone clip.

  trail-video example > trail.json
      Print a filled-in example config (the Chimney Rock video).

  trail-video shots trail.json <360.mp4> <project dir>
      Render every shot in trail.json with reframe-360, ONE AT A TIME (an 8K
      decode takes ~2.5 GB; seven at once ran a 15 GB machine out of memory),
      then join them with 0.5 s crossfades into <project>/assets/base.mp4.
      A shot already rendered with the same settings is kept, so changing one
      shot re-renders only that one. Writes <project>/shots/sheet.jpg (first,
      middle and last frame of each shot): look at it before going on.

  trail-video music "<prompt>" <out.wav> [seconds]
      A draft music bed from local MusicGen, looped to length. DRAFT ONLY: the
      weights are CC-BY-NC, not licensed for advertising.

  trail-video project trail.json <project dir> --logo L.png --endcard E.png
                      [--music bed.wav]
      Record the voice lines (Kokoro) and write the HyperFrames project:
      index.html, compositions/ov.html, assets. Then check, snapshot, render
      and video-finish as the sedona-trail-videos skill says.
"""
import glob, json, os, shutil, subprocess, sys, tempfile

FADE = 0.5
EXAMPLE = {
    "size": "1920x1080",
    "kicker": "Sedona trail review",
    "title": "Chimney Rock",
    "sub": "Thunder Mountain Trail & Chimney Rock Pass Loop · West Sedona",
    "stats": [["Distance", "1.8 mi"], ["Climb", "+360 ft"], ["Time", "~53 min"],
              ["Difficulty", "Moderate"], ["Route", "Loop"]],
    "features": [["Family", "Kid friendly"], ["Dogs", "On leash"], ["Expect", "Big views"]],
    "tip": ["Best light", "Late afternoon,<br>when the red rock glows"],
    "cta": ["Free trail guide", "Map, 3D flyover &amp; offline maps<br>SedonaPassport.com"],
    "voice": "af_heart",
    "vo": {
        "title": "This is Chimney Rock, in West Sedona.",
        "stats": "The Thunder Mountain and Chimney Rock Pass loop is one point eight miles, with three hundred sixty feet of climb.",
        "features": "It's rated moderate, and takes about an hour. Good for kids, and dogs on a leash.",
        "tip": "Go late in the day, when the red rock glows.",
        "cta": "Get the full trail guide, free, at Sedona Passport dot com.",
    },
    "on": {"title": [1, 1], "stats": [3, 4], "features": [5, 5], "tip": [6, 6], "cta": [7, 7]},
    "end_seconds": 5.0,
    "shots": [
        {"start": 1.0, "duration": 7.0, "note": "sun, pan right to the rock",
         "keys": [{"t": 0, "yaw": -80, "pitch": 2, "fov": 100}, {"t": 7, "yaw": 5, "pitch": -4, "fov": 95}]},
        {"start": 16.0, "duration": 6.0, "note": "flying toward the spire, no text",
         "keys": [{"t": 0, "yaw": -8, "pitch": -12, "fov": 105}, {"t": 6, "yaw": 12, "pitch": 0, "fov": 95}]},
        {"start": 34.0, "duration": 6.5, "note": "push in on the spire",
         "keys": [{"t": 0, "yaw": 60, "pitch": 2, "fov": 100}, {"t": 6.5, "yaw": 92, "pitch": 15, "fov": 74}]},
        {"start": 50.0, "duration": 6.0, "note": "cliff pass",
         "keys": [{"t": 0, "yaw": -60, "pitch": 2, "fov": 95}, {"t": 6, "yaw": -105, "pitch": 5, "fov": 85}]},
        {"start": 67.0, "duration": 7.0, "note": "straight down, tilt up to the cliffs",
         "keys": [{"t": 0, "yaw": 180, "pitch": -88, "fov": 95}, {"t": 7, "yaw": 180, "pitch": -4, "fov": 100}]},
        {"start": 85.0, "duration": 7.0, "note": "ledge, pan to the town",
         "keys": [{"t": 0, "yaw": -100, "pitch": -10, "fov": 100}, {"t": 7, "yaw": -5, "pitch": -8, "fov": 100}]},
        {"start": 99.5, "duration": 7.5, "note": "balanced rock over the valley",
         "keys": [{"t": 0, "yaw": 125, "pitch": -10, "fov": 95}, {"t": 7.5, "yaw": 88, "pitch": -6, "fov": 102}]},
    ],
}


def die(msg):
    sys.exit("trail-video: " + msg)


def run(cmd, **kw):
    r = subprocess.run(cmd, capture_output=True, text=True, **kw)
    if r.returncode:
        die("failed: %s\n%s" % (" ".join(map(str, cmd))[:300], (r.stderr or r.stdout)[-1500:]))
    return r.stdout


def duration(path):
    return float(run(["ffprobe", "-v", "error", "-show_entries", "format=duration",
                      "-of", "csv=p=0", path]).strip())


def hf():
    hits = sorted(glob.glob(os.path.expanduser(
        "~/.claude/plugins/cache/hyperframes/hyperframes/*/hyperframes/scripts/plugin-cli.mjs")))
    if not hits:
        die("HyperFrames plugin not found (tools/hyperframes.sh installs it)")
    return ["node", hits[-1]]


def load(path):
    cfg = json.load(open(path))
    if not cfg.get("shots"):
        die("no shots in " + path)
    return cfg


def starts(cfg):
    """Where each shot starts in the joined video, plus the total length."""
    out, t = [], 0.0
    for s in cfg["shots"]:
        out.append(t)
        t += s["duration"] - FADE
    return out, t + FADE


def cmd_shots(cfg_path, src, proj):
    cfg = load(cfg_path)
    size = cfg.get("size", "1920x1080")
    sdir = os.path.join(proj, "shots")
    os.makedirs(sdir, exist_ok=True)
    os.makedirs(os.path.join(proj, "assets"), exist_ok=True)
    files = []
    for i, s in enumerate(cfg["shots"], 1):
        out = os.path.join(sdir, "%02d.mp4" % i)
        stamp = json.dumps([src, size, s["start"], s["duration"], s["keys"]], sort_keys=True)
        sfile = out + ".json"
        if os.path.exists(out) and os.path.exists(sfile) and open(sfile).read() == stamp:
            print("shot %d: kept" % i)
        else:
            kfile = os.path.join(sdir, "%02d.keys.json" % i)
            json.dump(s["keys"], open(kfile, "w"))
            print("shot %d: rendering %.1fs from %.1fs ..." % (i, s["duration"], s["start"]), flush=True)
            run(["reframe-360", "render", src, out, "--keys", kfile, "--size", size,
                 "--start", str(s["start"]), "--duration", str(s["duration"]), "--crf", "15"])
            open(sfile, "w").write(stamp)
        files.append(out)
    # Join with crossfades. fps=30 and settb make xfade accept the 29.97 shots.
    cmd = ["ffmpeg", "-loglevel", "error", "-y"]
    for f in files:
        cmd += ["-i", f]
    parts = ["[%d:v]fps=30,settb=AVTB[v%d]" % (i, i) for i in range(len(files))]
    st, total = starts(cfg)
    last = "v0"
    for i in range(1, len(files)):
        nxt = "x%d" % i
        parts.append("[%s][v%d]xfade=transition=fade:duration=%s:offset=%.3f[%s]" % (last, i, FADE, st[i], nxt))
        last = nxt
    parts.append("[%s]eq=saturation=1.06:contrast=1.03[out]" % last)
    base = os.path.join(proj, "assets", "base.mp4")
    run(cmd + ["-filter_complex", ";".join(parts), "-map", "[out]", "-an", "-c:v", "libx264",
               "-crf", "14", "-preset", "medium", "-pix_fmt", "yuv420p", "-g", "30", base])
    # Review sheet: first, middle, last frame of every shot.
    rows = []
    for i, f in enumerate(files, 1):
        row = os.path.join(sdir, "%02d.jpg" % i)
        n = max(int(duration(f) * 29.97) - 2, 2)
        run(["ffmpeg", "-loglevel", "error", "-y", "-i", f, "-vf",
             "select='eq(n,0)+eq(n,%d)+eq(n,%d)',scale=640:-1,tile=3x1" % (n // 2, n),
             "-vsync", "0", "-frames:v", "1", "-q:v", "4", row])
        rows.append(row)
    cmd = ["ffmpeg", "-loglevel", "error", "-y"]
    for r in rows:
        cmd += ["-i", r]
    sheet = os.path.join(sdir, "sheet.jpg")
    if len(rows) > 1:
        run(cmd + ["-filter_complex", "vstack=%d" % len(rows), "-q:v", "4", sheet])
    else:
        shutil.copy(rows[0], sheet)
    print("joined: %s  (%.1f s)" % (base, duration(base)))
    print("shot starts in the joined video: " + ", ".join("%.1f" % x for x in st))
    print("LOOK AT " + sheet + " before going on.")


def cmd_music(prompt, out, seconds):
    py = "/opt/hyperframes-venv/bin/python"
    if not os.path.exists(py):
        die("MusicGen venv not found (tools/hyperframes.sh installs it; CLAUDE_TOOLS_SKIP=musicgen leaves it out)")
    code = r'''
import sys, wave, torch, numpy as np
from transformers import AutoProcessor, MusicgenForConditionalGeneration
torch.manual_seed(23)
p = AutoProcessor.from_pretrained("facebook/musicgen-small")
m = MusicgenForConditionalGeneration.from_pretrained("facebook/musicgen-small")
a = m.generate(**p(text=[sys.argv[1]], padding=True, return_tensors="pt"),
               do_sample=True, guidance_scale=3, max_new_tokens=1500)
w = wave.open(sys.argv[2], "wb"); w.setnchannels(1); w.setsampwidth(2)
w.setframerate(m.config.audio_encoder.sampling_rate)
w.writeframes((np.clip(a[0, 0].numpy(), -1, 1) * 32767).astype("<i2").tobytes()); w.close()
'''
    with tempfile.TemporaryDirectory() as tmp:
        seed = os.path.join(tmp, "seed.wav")
        print("generating ~30 s of music (several minutes on CPU; do not run it beside a render) ...", flush=True)
        run([py, "-I", "-c", code, prompt, seed])
        fo = max(seconds - 3.0, 0)
        run(["ffmpeg", "-loglevel", "error", "-y", "-stream_loop", "3", "-i", seed, "-af",
             "atrim=0:%s,loudnorm=I=-16:TP=-1.5,afade=t=in:d=0.8,afade=t=out:st=%s:d=3,"
             "aresample=44100,pan=stereo|c0=c0|c1=c0" % (seconds, fo), out])
    print("draft bed: %s (%.1f s). Not licensed for advertising." % (out, duration(out)))


CSS = '''
@font-face{font-family:"Rustic Delight";src:url("assets/fonts/RusticDelight.ttf") format("truetype");font-weight:400;font-style:normal}
#root{position:absolute;inset:0;overflow:hidden;font-family:"Montserrat",sans-serif;color:#fff}
#shade{position:absolute;left:0;right:0;bottom:0;height:520px;background:linear-gradient(to top,rgba(10,5,2,.72),rgba(10,5,2,0));opacity:0}
#title{position:absolute;left:110px;bottom:150px;opacity:0}
#t-k{font-size:30px;font-weight:800;letter-spacing:.3em;color:#ffb37a;text-transform:uppercase;text-shadow:0 2px 14px rgba(0,0,0,.7)}
#t-h{margin-top:6px;font-family:"Rustic Delight",serif;font-size:170px;line-height:1;text-shadow:0 6px 40px rgba(0,0,0,.65)}
#t-s{margin-top:14px;font-size:40px;font-weight:600;text-shadow:0 2px 16px rgba(0,0,0,.8)}
.row{position:absolute;left:110px;bottom:120px;display:flex;gap:22px}
.chip{padding:20px 30px 22px;border-radius:22px;background:rgba(24,12,6,.82);box-shadow:0 14px 40px rgba(0,0,0,.45),inset 0 0 0 2px rgba(255,180,130,.35);opacity:0}
.chip .k{font-size:28px;font-weight:800;letter-spacing:.2em;color:#ffb37a;text-transform:uppercase}
.chip .v{margin-top:6px;font-size:50px;font-weight:800;line-height:1.05}
.line{position:absolute;left:110px;bottom:130px;opacity:0}
.line .k{font-size:28px;font-weight:800;letter-spacing:.28em;color:#ffb37a;text-transform:uppercase;text-shadow:0 2px 14px rgba(0,0,0,.7)}
.line .v{margin-top:8px;font-size:72px;font-weight:800;line-height:1.08;text-shadow:0 4px 26px rgba(0,0,0,.75)}
#wm{position:absolute;right:70px;bottom:70px;width:170px;height:170px;opacity:0;filter:drop-shadow(0 8px 18px rgba(0,0,0,.5))}
#end{position:absolute;inset:0;opacity:0;background:#f1dfbd}
#end img{position:absolute;inset:0;width:100%;height:100%}
'''


def cmd_project(cfg_path, proj, logo, endcard, music):
    cfg = load(cfg_path)
    proj = os.path.abspath(proj)  # the voice step runs inside the project folder
    size = cfg.get("size", "1920x1080")
    if size != "1920x1080":
        die("the overlay layout is built for 1920x1080 only so far; a 9:16 layout has not been made yet")
    W, H = 1920, 1080
    base = os.path.join(proj, "assets", "base.mp4")
    if not os.path.exists(base):
        die("run 'trail-video shots' first: %s is missing" % base)
    for d in ("assets/vo", "assets/img", "assets/fonts", "assets/bgm", "compositions"):
        os.makedirs(os.path.join(proj, d), exist_ok=True)
    cli = hf()
    # Project settings files come from HyperFrames' own scaffold.
    if not os.path.exists(os.path.join(proj, "hyperframes.json")):
        with tempfile.TemporaryDirectory() as tmp:
            subprocess.run(cli + ["init", os.path.join(tmp, "s"), "--skip-skills", "--skill=hyperframes"],
                           capture_output=True, text=True)
            for f in ("hyperframes.json", "package.json", "meta.json"):
                src = os.path.join(tmp, "s", f)
                if os.path.exists(src):
                    shutil.copy(src, os.path.join(proj, f))
    font = os.path.join(proj, "assets/fonts/RusticDelight.ttf")
    if not os.path.exists(font):
        run(["curl", "-fsSL", "-o", font, "https://www.sedonapassport.com/fonts/RusticDelight.ttf"])
    run(["ffmpeg", "-loglevel", "error", "-y", "-i", logo, "-vf", "scale=420:-1",
         os.path.join(proj, "assets/img/wm.png")])
    run(["ffmpeg", "-loglevel", "error", "-y", "-i", endcard, "-vf",
         "scale=%d:%d:force_original_aspect_ratio=increase,crop=%d:%d" % (W, H, W, H), "-q:v", "2",
         os.path.join(proj, "assets/img/end.jpg")])

    st, base_len = starts(cfg)
    base_len = min(base_len, duration(base))
    end_at = base_len - FADE
    total = round(end_at + float(cfg.get("end_seconds", 5.0)), 2)
    st.append(base_len)

    def span(name):
        a, b = cfg["on"][name]
        return st[a - 1] + (0.8 if a == 1 else 0.6), st[b] - 0.5 - (0.3 if b == len(cfg["shots"]) else 0)

    vo, audio = {}, []
    for n, (name, text) in enumerate(cfg.get("vo", {}).items(), 1):
        if not text or name not in cfg["on"]:
            continue
        wav = os.path.join(proj, "assets/vo/%s.wav" % name)
        run(cli + ["tts", text, "-o", wav, "-v", cfg.get("voice", "af_heart")], cwd=proj)
        a, b = span(name)
        d = duration(wav)
        vo[name] = d
        if a + 0.4 + d > b + 0.6:
            print("WARNING: voice line '%s' is %.1f s but its shots give it %.1f s; shorten it or lengthen the shot"
                  % (name, d, b - a))
        audio.append('<audio id="vo-%s" class="clip" src="assets/vo/%s.wav" data-start="%.2f" data-duration="%.2f" '
                     'data-track-index="3" data-volume="1"></audio>' % (name, name, a + 0.4, d))
    if music:
        shutil.copy(music, os.path.join(proj, "assets/bgm/bed.wav"))
        audio.append('<audio id="bed" class="clip" src="assets/bgm/bed.wav" data-start="0" data-duration="%s" '
                     'data-track-index="4" data-volume="0.22"></audio>' % total)

    def chips(prefix, items):
        return "".join('<div class="chip" id="%s%d"><div class="k">%s</div><div class="v">%s</div></div>'
                       % (prefix, i, k, v) for i, (k, v) in enumerate(items, 1))

    body = ['<div id="shade" data-layout-ignore></div>',
            '<div id="title"><div id="t-k">%s</div><div id="t-h">%s</div><div id="t-s">%s</div></div>'
            % (cfg.get("kicker", ""), cfg["title"], cfg.get("sub", "").replace("&", "&amp;").replace("&amp;amp;", "&amp;"))]
    js = ['const tl=gsap.timeline({paused:true});',
          'const inn=(s,t)=>tl.fromTo(s,{opacity:0,y:40},{opacity:1,y:0,duration:.5,ease:"power3.out"},t);',
          'const out=(s,t)=>tl.to(s,{opacity:0,duration:.35,ease:"power1.in"},t);',
          'const shade=(a,b)=>{tl.to("#shade",{opacity:1,duration:.5},a-.3);tl.to("#shade",{opacity:0,duration:.35},b);};',
          'tl.fromTo("#wm",{opacity:0},{opacity:.92,duration:.6},0.3);out("#wm",%.2f);' % (end_at - 0.1)]
    a, b = span("title")
    js.append('shade(%.2f,%.2f);inn("#title",%.2f);out("#title",%.2f);' % (a, b, a, b))
    for name, prefix in (("stats", "c"), ("features", "f")):
        items = cfg.get(name) or []
        if not items or name not in cfg["on"]:
            continue
        a, b = span(name)
        body.append('<div class="row" id="%s">%s</div>' % (name, chips(prefix, items)))
        gap = min((vo.get(name, 3.0) + 1.0) / len(items), (b - a - 1.0) / len(items))
        js.append('shade(%.2f,%.2f);' % (a, b))
        for i in range(len(items)):
            js.append('inn("#%s%d",%.2f);' % (prefix, i + 1, a + 0.4 + i * gap))
        js.append('out("#%s",%.2f);' % (name, b))
    for name in ("tip", "cta"):
        if not cfg.get(name) or name not in cfg["on"]:
            continue
        a, b = span(name)
        body.append('<div class="line" id="%s"><div class="k">%s</div><div class="v">%s</div></div>'
                    % (name, cfg[name][0], cfg[name][1]))
        js.append('shade(%.2f,%.2f);inn("#%s",%.2f);out("#%s",%.2f);' % (a, b, name, a, name, b))
    body.append('<img id="wm" src="assets/img/wm.png" alt="Sedona Passport" data-layout-allow-overlap>')
    body.append('<div id="end" data-layout-allow-occlusion><img src="assets/img/end.jpg" alt="SedonaPassport.com"></div>')
    js.append('tl.fromTo("#end",{opacity:0},{opacity:1,duration:.6,ease:"power2.out"},%.2f);' % end_at)
    js.append('tl.fromTo("#end img",{scale:1.06},{scale:1,duration:%.2f,ease:"power1.out"},%.2f);' % (total - end_at, end_at))
    js.append('window.__timelines["ov"]=tl;')
    open(os.path.join(proj, "compositions/ov.html"), "w").write(
        '<template>\n<style>%s</style>\n<div id="root" data-composition-id="ov" data-width="%d" data-height="%d">\n%s\n</div>\n'
        '<script>(function(){\n%s\n})();</script>\n</template>\n' % (CSS, W, H, "\n".join(body), "\n".join(js)))
    open(os.path.join(proj, "index.html"), "w").write('''<!doctype html>
<html lang="en"><head><meta charset="UTF-8" /><meta name="viewport" content="width=%(W)d, height=%(H)d" /><title>%(title)s</title>
<script src="https://cdn.jsdelivr.net/npm/gsap@3.15.0/dist/gsap.min.js"></script>
<style>*{margin:0;padding:0;box-sizing:border-box}html,body{margin:0;width:%(W)dpx;height:%(H)dpx;overflow:hidden;background:#000}#root{position:relative;width:%(W)dpx;height:%(H)dpx;overflow:hidden}#base{position:absolute;inset:0;width:%(W)dpx;height:%(H)dpx}</style></head>
<body><div id="root" data-composition-id="main" data-start="0" data-duration="%(total)s" data-width="%(W)d" data-height="%(H)d">
<video id="base" class="clip" src="assets/base.mp4" muted playsinline data-start="0" data-duration="%(blen).2f" data-track-index="0"></video>
<div id="ov" class="clip" data-composition-id="ov" data-composition-src="compositions/ov.html" data-start="0" data-duration="%(total)s" data-track-index="1" data-track-kind="graphics" data-width="%(W)d" data-height="%(H)d" style="position:absolute;inset:0;z-index:2"></div>
%(audio)s
</div>
<script>window.__timelines["main"] = gsap.timeline({ paused: true });</script>
</body></html>
''' % {"W": W, "H": H, "title": cfg["title"], "total": total, "blen": base_len - 0.03, "audio": "\n".join(audio)})
    print("project written: %s  (%.1f s%s)" % (proj, total, "" if music else ", NO MUSIC: pass --music"))
    print("next, inside it: hyperframes check --json, snapshot, render, then video-finish (see the sedona-trail-videos skill)")


def main():
    a = sys.argv[1:]
    if not a or a[0] in ("-h", "--help", "help"):
        print(__doc__)
        return

    def opt(name):
        if name in a:
            i = a.index(name)
            v = a[i + 1]
            del a[i:i + 2]
            return v
        return None

    if a[0] == "example":
        print(json.dumps(EXAMPLE, indent=1, ensure_ascii=False))
    elif a[0] == "shots" and len(a) == 4:
        cmd_shots(a[1], a[2], a[3])
    elif a[0] == "music" and len(a) in (3, 4):
        cmd_music(a[1], a[2], float(a[3]) if len(a) == 4 else 50.0)
    elif a[0] == "project":
        logo, endcard, music = opt("--logo"), opt("--endcard"), opt("--music")
        if len(a) != 3 or not logo or not endcard:
            die("usage: trail-video project trail.json <project dir> --logo L.png --endcard E.png [--music bed.wav]")
        cmd_project(a[1], a[2], logo, endcard, music)
    else:
        die("unknown or incomplete command; run trail-video --help")


main()
PY
chmod +x /usr/local/bin/trail-video
log "trail-video ready"

# 2. The skill.
mkdir -p "$SKILLS/sedona-trail-videos"
cat > "$SKILLS/sedona-trail-videos/SKILL.md" <<'MD'
---
name: sedona-trail-videos
description: Make a SedonaPassport trail video from Adam's Antigravity A1 360 drone footage - the "Sedona Trail Videos". Use when Adam says a new drone clip or trail video is in Dropbox, asks for a trail review or trail video, names a Sedona trail to make a video of, or asks for the Reel version of one. Holds where the files are, the exact steps, the house look and the known limits.
---

# Sedona Trail Videos

Adam flies an Antigravity A1 (a 360 drone) over a Sedona trail. You turn one
flight into a finished trail video for SedonaPassport.com: flat camera moves
cut from the 360 footage, the trail's name and stats, his watermark, a voice
line or two, music, and his end card. The first one, Chimney Rock
(2026-12-31, 1920x1080, 49 s), he called "absolutely perfect". Match it.

Work in the session's scratchpad. Follow the steps in order; each one says
what to look at before moving on.

## 1. Get the files

Everything arrives in one Dropbox folder:
`/adventure-passports/destination/sedona/drone/`

- `<name>NN.mp4`: a 360 export, 7680x3840, H.265, about 1.3 GB a minute.
- `<name>NN.gpx`: the flight's GPS track (see Limits).
- `logo-new3000.png`: the Sedona Passport badge, the watermark for every video.
- `freepassport01_1920x1080.png` (2048x1152): the widescreen end card.
  A 9:16 end card is a separate file; ask for it if a Reel is wanted and none
  is there.

List the folder with the Dropbox connector (`list_folder`, `recursive:false`),
then `download_link` and `curl -o` each file you need. A 2.3 GB clip took 27 s.

**Check the size first.** A video of 44 bytes is a placeholder: Antigravity
Studio writes it when an export starts, and Dropbox syncs it before the
export finishes. Tell Adam and wait.

Run `ffprobe` on the clip. Expect `hevc`, 7680x3840, `color_transfer=bt709`.
If it says HDR (`arib-std-b67` or `smpte2084`), stop and tell Adam to export
with HDR off; the HDR path is untested.

His export settings, for when he asks: 360 Video, Match Source resolution and
frame rate, bitrate Original, H.265, HDR off, APMP off, Export GPX ticked.

## 2. Get the trail's facts from the site

Find the trail on `https://www.sedonapassport.com/trails` (page source lists
`/trails/<slug>`), open its page with Playwright and read `body.innerText`:
name, distance, elevation gain, estimated time, difficulty, route type, trail
features, "Best times" line. **Use only what the page says or what Adam told
you.** Never invent an opinion, a rating or a tip. If two trails could match
the footage, say which you assumed.

## 3. Look around inside the clip

```bash
for t in 3 20 38 55 72 90 104; do reframe-360 look clip.mp4 --at $t -o look/l$t.jpg; done
```

Run these one after another or two at a time, not all at once. Each sheet
shows front, right, back, left, front-down and straight down at that moment.
Read them (stack three or four into one image with ffmpeg to save looks).
Note where the named landmark is at each time and where the sun is.

## 4. Choose seven shots

`trail-video example > trail.json` prints the Chimney Rock config. Edit it.
A shot is a start time in the clip, a length (6-7.5 s) and two camera
keyframes (`yaw` + right, `pitch` + up, `fov` degrees). What worked:

1. **Open on the sun, pan to the rock** (yaw sweep of ~85 degrees over 7 s).
2. **Fly toward the landmark**, almost no camera move, no text over it.
3. **Push in**: fov 100 to ~74 while tilting up so the landmark stays whole.
4. **A pass along the cliff** with a slow 45 degree pan.
5. **Tilt up** from straight down (pitch -88) to the horizon.
6. **Pan from rock to the town or valley.**
7. **A calm closing view** with room at the bottom left for the last text.

Rules: keep fov between 72 and 105; move yaw or pitch by at most ~15 degrees
a second; keep the top of the landmark at least a tenth of the frame below
the top edge (the first try cut the spire off; raising pitch by 10 fixed it);
leave the bottom-left third free of the brightest detail, because text sits
there; avoid pointing straight at the sun for a whole shot.

## 5. Render and join the shots

```bash
trail-video shots trail.json clip.mp4 proj
```

About a minute a shot. It renders **one at a time on purpose**: seven 8K
renders at once ran the machine out of memory. Do not start MusicGen or
another render beside it. Then **look at `proj/shots/sheet.jpg`**: first,
middle and last frame of each shot. Fix any shot's keyframes in `trail.json`
and run the same command again; only changed shots re-render.

## 6. Words

In `trail.json`: `title` (the landmark, short), `sub` (the listing's full
name and area), `stats` (up to five chips), `features` (up to three chips),
`tip`, `cta`, and one voice line for each in `vo`. `on` says which shots each
one sits over. Voice lines: plain sentences, numbers spelled out ("one point
eight miles"), "Sedona Passport dot com". Keep each line shorter than its
shots; the tool warns when one is not.

If Adam sent his own notes or a voice memo, build the lines from his words
and call the kicker "Sedona trail review". With listing facts only, it is a
trail guide, not a review: say so when you deliver.

## 7. Music

```bash
trail-video music "cinematic ambient acoustic guitar with soft warm pads, slow and spacious, golden hour desert landscape, calm, hopeful, 80 bpm, clean mix, no vocals, no drums" bed.wav 50
```

Several minutes. This is a **draft**: MusicGen's weights are non-commercial.
For a video that will run as an ad, ask Adam for a track he has rights to, or
his OK for a paid generation, and pass that file instead.

## 8. Build, check, render, finish

```bash
trail-video project trail.json proj --logo logo-new3000.png --endcard freepassport01_1920x1080.png --music bed.wav
```

Then load the `hyperframes:hyperframes` skill and, inside `proj`:
`hyperframes check --json` (fix errors), `hyperframes snapshot --no-end --at`
one time inside every shot and one in the end card, and **read the contact
sheet**: text readable, nothing over the landmark, watermark bottom right,
end card whole. Then `hyperframes render -o renders/raw.mp4 --skill=hyperframes --quiet`
(about 5 minutes) and

```bash
video-finish renders/raw.mp4 "<Trail> - Trail Review - 16x9 v1.mp4"
```

Read its QC sheet. Expect about -14 LUFS, no black, silent or frozen sections.

## 9. Deliver

Name: `<Trail> - Trail Review - 16x9 v1.mp4` (`9x16` for a Reel; raise the
version for each revision). Send it with SendUserFile. **Uploading to Dropbox
from a cloud session does not work** (the connector's `put_file` refuses:
"request must declare file upload capability", tried 2026-12-31), so Adam
saves it from the chat. Tell him, in plain words: what is in the cut shot by
shot, that the voice is a computer voice and the music a draft, that loudness
is measured but you cannot listen, and anything you assumed.

## The house look

Set by `trail-video project`; change it only when Adam asks.

- Text bottom left, 110 px in: orange small-caps kicker, white headline.
  Title in Rustic Delight (the site's headline font), the rest Montserrat.
- Stats as dark rounded chips with an orange label, appearing one by one in
  time with the voice.
- A soft dark gradient behind text only while text is up.
- Badge watermark bottom right, 170 px, from start until the end card.
- 0.5 s crossfades between shots; colour lifted slightly (saturation 1.06).
- His end card for the last 5 s with a slow settle.

## Limits and open ends

- **`trail-video project` builds 1920x1080 only.** A 9:16 Reel was made by
  hand for Chimney Rock (2026-12-31) and its files are in the claude-tools
  repo under `reference/sedona-trail-videos/`, and installed beside this
  skill in `~/.claude/skills/sedona-trail-videos/reference/`:
  `chimney-rock-reel.trail.json` (the shots), `reel-overlay.html` and
  `reel-index.html` (the vertical layout). To make a Reel: set
  `"size": "1080x1920"` in trail.json, use fov 50-66 (the frame is narrow),
  run `trail-video shots`, then copy and edit those two HTML files into the
  project. **Instagram safe area (Adam asked that the logo and text never
  get cut off):** the feed and profile grid crop a Reel to its middle, losing
  about the top and bottom 285 px, and the caption and buttons cover the
  bottom 420 px and the lower right edge. So keep the logo and all words
  between 300 px and 1330 px from the top and inside 60 px to 920 px across:
  watermark top right at 300 px, title centred at 425 px, sub-line at 620 px,
  chips wrapping from 935 px, text lines at 1030 px, 860 px wide. End card:
  `freepassport01_9x16.jpg` in the Dropbox folder, shown inset over a blurred
  copy of itself so its sign, QR code and offer stay in view:
  `ffmpeg -i card.jpg -filter_complex "[0]split[a][b];[a]scale=1080:1920,gblur=sigma=28,eq=brightness=-0.06[bg];[b]scale=842:1498,pad=854:1510:6:6:color=0xf4e6c8[c];[bg][c]overlay=113:150" end.jpg`
  Moving this layout into `trail-video project` is the next improvement.
- **For the Reel Adam asked for different angles from the widescreen cut**
  and the "tiny planet" look. A spinning planet opening, 5 s:
  `ffmpeg -ss 18 -t 5 -i clip.mp4 -vf "scale=3840:1920,v360=e:sg:pitch=-90:d_fov=324:w=2420:h=2420,rotate=angle=0.10*t:fillcolor=black,crop=1080:1920:670:130,fps=30" -an -c:v libx264 -crf 14 -pix_fmt yuv420p planet.mp4`
  (the 2420 square is what keeps the rotated corners out of frame), then
  crossfade it in front of `base.mp4` with xfade. Other angles that worked:
  looking backward while flying forward (yaw 180), and straight down with a
  slow turn.
- **The GPX track is unused.** For Chimney Rock it covered a 3-minute flight
  and the exported clip was 1 min 47 s, so the two could not be lined up. If
  a clip is exported untrimmed, the track could draw a route map.
- **The drone records no useful sound.** Videos are voice and music only.
- **Antigravity Studio cannot run here.** Adam exports; you reframe.
- Each finished 16:9 file is about 110 MB; offer a smaller copy if needed.
- One clip so far has been a single continuous flight. For several clips in
  one video, run `shots` per clip into separate project folders and join the
  `base.mp4` files yourself.

Start a new session for each video; a long session costs far more per step.
MD
# The Reel template (shot list and vertical layout) sits beside the skill, so a
# session reads it without cloning this repo.
ref="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/reference/sedona-trail-videos"
if [ -d "$ref" ]; then
  mkdir -p "$SKILLS/sedona-trail-videos/reference"
  cp -f "$ref"/* "$SKILLS/sedona-trail-videos/reference/"
fi
log "sedona-trail-videos skill ready"
