import sys, math, subprocess, numpy as np, cv2
SRC, OUT = sys.argv[1], sys.argv[2]
W, H, FPS = 1080, 1920, 30
SW, SH = 3840, 1920
xs = (np.arange(W, dtype=np.float32) - (W - 1) / 2) / (W / 2)
def sm(a, b, t):
    x = min(max((t - a) / (b - a), 0.0), 1.0)
    return x * x * x * (x * (x * 6 - 15) + 10)
def lerp(a, b, x): return a + (b - a) * x
def maps(c):
    ys = (np.arange(H, dtype=np.float32) - (H - 1) / 2 - c["cy"]) / (W / 2)
    X, Y = np.meshgrid(xs, ys)
    rho = np.sqrt(X * X + Y * Y) + 1e-9
    fov = math.radians(c["fov"]); s = c["s"]
    th_st = 2 * np.arctan(math.tan(fov / 4) * rho)
    if s >= 0.999: th = th_st
    else:
        th_re = np.arctan(math.tan(min(fov, math.radians(170)) / 2) * rho)
        th = (1 - s) * th_re + s * th_st
    st = np.sin(th)
    x, y, z = st * X / rho, -st * Y / rho, np.cos(th)
    ro, pi, ya = (math.radians(c[k]) for k in ("roll", "pitch", "yaw"))
    x, y = x * math.cos(ro) - y * math.sin(ro), x * math.sin(ro) + y * math.cos(ro)
    y, z = y * math.cos(pi) + z * math.sin(pi), -y * math.sin(pi) + z * math.cos(pi)
    x, z = x * math.cos(ya) + z * math.sin(ya), -x * math.sin(ya) + z * math.cos(ya)
    lon = np.arctan2(x, z); lat = np.arcsin(np.clip(y, -1, 1))
    mx = ((lon / (2 * math.pi) + 0.5) * SW).astype(np.float32) % SW
    my = ((0.5 - lat / math.pi) * SH).astype(np.float32)
    return mx, np.clip(my, 0, SH - 1)

def seg1(t):
    c = dict(yaw=-200 + 6 * t, pitch=-90.0, roll=0.0, fov=250.0, s=1.0, cy=120.0)
    if t > 1.8:
        e = sm(1.8, 4.3, t)
        c.update(yaw=lerp(-200 + 6 * 1.8, 8, e), pitch=lerp(-90, -2, e), fov=lerp(250, 62, e) if e < 1 else 62, cy=lerp(120, 0, e))
        c["fov"] = 250 * (62 / 250) ** e          # zoom evenly, not linearly
        c["s"] = 1 - sm(170, 75, 0) if False else min(max((c["fov"] - 75) / (170 - 75), 0), 1)
    if t > 4.3:
        e = (t - 4.3) / 3.2
        c.update(yaw=lerp(8, 12, e), pitch=lerp(-2, 0, e), fov=lerp(62, 58, e), s=0.0, cy=0.0)
    if t > 7.5:
        e = ((t - 7.5) / 0.5) ** 2.2
        c.update(roll=170 * e, fov=lerp(c["fov"], 80, e))
    return c
def seg2(t):
    c = dict(yaw=-102.0, pitch=6.0, roll=0.0, fov=62.0, s=0.0, cy=0.0)
    if t < 0.5:
        e = 1 - (1 - t / 0.5) ** 2.2
        c.update(roll=-170 * (1 - e), fov=lerp(80, 62, e))
    elif t <= 4.0:
        e = (t - 0.5) / 3.5
        c.update(yaw=lerp(-102, -88, e), pitch=lerp(6, 8, e), fov=lerp(62, 58, e))
    else:
        e = sm(4.0, 6.5, t)
        f = 58 * (250 / 58) ** e
        c.update(yaw=lerp(-88, 60, e) + 6 * max(t - 6.5, 0), pitch=lerp(8, -90, e), fov=f,
                 s=min(max((f - 75) / (170 - 75), 0), 1), cy=lerp(0, 60, e))
    return c

enc = subprocess.Popen(["ffmpeg", "-loglevel", "error", "-y", "-f", "rawvideo", "-pix_fmt", "bgr24", "-s", f"{W}x{H}",
    "-r", str(FPS), "-i", "-", "-an", "-c:v", "libx264", "-crf", "14", "-pix_fmt", "yuv420p", OUT], stdin=subprocess.PIPE)
for start, dur, cam in ((18.0, 8.0, seg1), (54.0, 8.5, seg2)):
    dec = subprocess.Popen(["ffmpeg", "-loglevel", "error", "-ss", str(start), "-t", str(dur), "-i", SRC,
        "-vf", f"scale={SW}:{SH},fps={FPS}", "-f", "rawvideo", "-pix_fmt", "bgr24", "-"], stdout=subprocess.PIPE)
    n = 0
    while True:
        raw = dec.stdout.read(SW * SH * 3)
        if len(raw) < SW * SH * 3: break
        fr = np.frombuffer(raw, np.uint8).reshape(SH, SW, 3)
        t = n / FPS
        a, b = cam(t), cam(min(t + 0.6 / FPS, dur))
        move = abs(b["roll"] - a["roll"]) + abs(b["pitch"] - a["pitch"]) + abs(b["yaw"] - a["yaw"]) * math.cos(math.radians(a["pitch"])) + abs(b["fov"] - a["fov"]) * 0.3
        k = 1 if move < 0.25 else (5 if move < 1.5 else 14)
        acc = np.zeros((H, W, 3), np.float32)
        for i in range(k):
            c = cam(min(t + 0.6 / FPS * i / max(k - 1, 1), dur))
            acc += cv2.remap(fr, *maps(c), cv2.INTER_LINEAR, borderMode=cv2.BORDER_WRAP)
        enc.stdin.write((acc / k).astype(np.uint8).tobytes())
        n += 1
    dec.wait(); print("segment", start, n, "frames", flush=True)
enc.stdin.close(); enc.wait()
