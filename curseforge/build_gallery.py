"""Free suite - CurseForge gallery builder (style guide: graphite + ember, 2048x1024, Inter).

Usage (from the repo root):  python3 curseforge/build_gallery.py
Reads   curseforge/slides.json  and the logo curseforge/images/<Addon>-logo-400.png
Writes  curseforge/images/<prefix>_<n>.png  (2048x1024)

Each slide lists screenshot frames. A frame is filled with curseforge/shots/<shot id>.png (or .jpg) when that file
exists (cropped to fit, centred; a shot much wider or taller than its frame is shown whole instead); otherwise it is
drawn as a dashed orange placeholder that says what to capture.
--published: missing screenshots are left out, and a slide with none is skipped (writes curseforge/gallery.json with
the slides kept, for the description's gallery list).
"""
import json, os, sys, base64, html, asyncio
from PIL import Image
PUBLISHED = "--published" in sys.argv
from playwright.async_api import async_playwright

ROOT = os.getcwd()
CF = os.path.join(ROOT, "curseforge")
data = json.load(open(os.path.join(CF, "slides.json"), encoding="utf-8"))
ADDON, NAME, PREFIX = data["addon"], data["name"], data["prefix"]

def b64(path):
    mime = "image/jpeg" if path.lower().endswith((".jpg", ".jpeg")) else "image/png"
    with open(path, "rb") as f:
        return "data:" + mime + ";base64," + base64.b64encode(f.read()).decode()

def shot_path(sid):
    for ext in (".png", ".jpg"):
        p = os.path.join(CF, "shots", sid + ext)
        if os.path.exists(p): return p

LOGO = b64(os.path.join(CF, "images", f"{ADDON}-logo-400.png"))

def md(s):
    """`code` -> orange code, **bold** -> bold; everything else escaped."""
    s = html.escape(s)
    out, code, bold = "", False, False
    i = 0
    while i < len(s):
        if s[i] == "`":
            out += "</code>" if code else "<code>"; code = not code; i += 1; continue
        if s.startswith("**", i):
            out += "</b>" if bold else "<b>"; bold = not bold; i += 2; continue
        out += s[i]; i += 1
    return out

def frame(shot, w, h):
    path = shot_path(shot["id"])
    style = f"width:{w}px;height:{h}px"
    if path:
        iw, ih = Image.open(path).size
        r = (iw / ih) / (w / h)
        if r > 1.12: h = max(60, int(w * ih / iw))      # much wider than the frame: the frame takes its shape
        elif r < 1 / 1.12: w = max(60, int(h * iw / ih))   # much taller: same
        style = f"width:{w}px;height:{h}px"
        inner = f'<div class="shot" style="{style};background-image:url({b64(path)})"></div>'
    else:
        inner = (f'<div class="hole" style="{style}"><div class="hl">SCREENSHOT</div>'
                 f'<div class="hw">{md(shot["what"])}</div>'
                 f'<div class="hf">shots/{html.escape(shot["id"])}.png</div></div>')
    tag = f'<div class="tag">{md(shot["tag"])}</div>' if shot.get("tag") else ""
    return f'<div class="fr">{inner}{tag}</div>'

CSS = """
*{box-sizing:border-box;margin:0;padding:0}
body{width:1024px;height:512px;overflow:hidden;font-family:Inter,sans-serif;color:#eceef3;
 background:linear-gradient(135deg,#1c1d22 0%,#121317 60%,#0e0f12 100%);position:relative}
.halo{position:absolute;right:-120px;top:-160px;width:520px;height:420px;border-radius:50%;
 background:radial-gradient(closest-side,rgba(255,138,61,.30),rgba(255,138,61,0));filter:blur(10px)}
.top{position:absolute;left:0;right:0;top:0;height:3px;background:#ff8a3d}
.left{position:absolute;left:44px;top:40px;width:380px}
.right{position:absolute;right:36px;top:36px;bottom:36px;width:520px;display:flex;flex-direction:column;
 gap:26px;justify-content:center;align-items:center}
.brand{display:flex;align-items:center;gap:10px;margin-bottom:22px}
.brand img{width:34px;height:34px}
.brand span{font-size:14px;color:#b3b6bf;letter-spacing:.06em;text-transform:uppercase}
.suite{font-size:10px;color:#ff8a3d;letter-spacing:.14em;text-transform:uppercase;margin-bottom:8px}
h1{font-size:54px;font-weight:800;line-height:1.02;margin-bottom:14px}
h2{font-size:30px;font-weight:800;line-height:1.1;margin-bottom:12px}
p{font-size:14px;line-height:1.5;color:#c4c7cf;margin-bottom:14px}
ul{list-style:none}
li{font-size:14px;line-height:1.45;color:#dfe1e7;margin:0 0 9px 18px;position:relative}
li:before{content:"";position:absolute;left:-16px;top:7px;width:7px;height:7px;border-radius:50%;background:#ff8a3d}
code{font-family:"DejaVu Sans Mono",monospace;font-size:12.5px;color:#ff8a3d;background:rgba(255,138,61,.10);
 padding:1px 5px;border-radius:4px}
b{color:#fff}
.hero .logo{width:72px;height:72px;margin-bottom:18px;border-radius:16px}
.fr{position:relative}
.shot{background-size:cover;background-repeat:no-repeat;background-color:#0b0c0e;background-position:center;border:1px solid rgba(255,255,255,.14);
 border-radius:8px;box-shadow:0 14px 34px rgba(0,0,0,.55)}
.hole{border:2px dashed rgba(255,138,61,.85);border-radius:8px;background:rgba(255,138,61,.05);
 display:flex;flex-direction:column;justify-content:center;align-items:center;text-align:center;padding:18px}
.hl{font-size:11px;letter-spacing:.2em;color:#ff8a3d;font-weight:700;margin-bottom:8px}
.hw{font-size:14px;color:#e6e7ec;line-height:1.4;max-width:90%}
.hf{font-size:11px;color:#80838f;margin-top:10px;font-family:"DejaVu Sans Mono",monospace}
.tag{position:absolute;left:12px;bottom:-11px;background:#ff8a3d;color:#1a0d05;font-size:11px;font-weight:700;
 padding:4px 9px;border-radius:5px;box-shadow:0 4px 10px rgba(0,0,0,.4)}
"""

def page(slide, first):
    shots = slide.get("shots", [])
    n = max(1, len(shots))
    # one big frame, or two stacked
    if n == 1:
        sizes = [(520, 400)]
    else:
        sizes = [(520, int((420 - 26 * (n - 1)) / n))] * n
    frames = "".join(frame(s, w, h) for s, (w, h) in zip(shots, sizes))
    bullets = "".join(f"<li>{md(b)}</li>" for b in slide.get("bullets", []))
    if first:
        left = (f'<div class="left hero"><img class="logo" src="{LOGO}"><div class="suite">Free suite · WoW Forever</div>'
                f'<h1>{md(NAME)}</h1><p>{md(slide.get("text", ""))}</p><ul>{bullets}</ul></div>')
    else:
        left = (f'<div class="left"><div class="brand"><img src="{LOGO}"><span>{md(NAME)}</span></div>'
                f'<h2>{md(slide["title"])}</h2><p>{md(slide.get("text", ""))}</p><ul>{bullets}</ul></div>')
    return f'<html><head><meta charset="utf-8"><style>{CSS}</style></head><body><div class="halo"></div><div class="top"></div>{left}<div class="right">{frames}</div></body></html>'

if PUBLISHED:
    kept = []
    for s in data["slides"]:
        s = dict(s); s["shots"] = [x for x in s.get("shots", []) if shot_path(x["id"])]
        if s["shots"]: kept.append(s)
    data["slides"] = kept

async def main():
    out_dir = os.path.join(CF, "images")
    async with async_playwright() as p:
        b = await p.chromium.launch()
        pg = await b.new_page(viewport={"width": 1024, "height": 512}, device_scale_factor=2)
        for i, slide in enumerate(data["slides"], 1):
            await pg.set_content(page(slide, i == 1))
            await pg.wait_for_timeout(150)
            path = os.path.join(out_dir, f"{PREFIX}_{i}.png")
            await pg.screenshot(path=path)
            print("wrote", os.path.relpath(path, ROOT))
        await b.close()
    if PUBLISHED:
        json.dump([{"file": f"images/{PREFIX}_{i}.png", "title": s.get("title", NAME), "text": s.get("text", "")}
                   for i, s in enumerate(data["slides"], 1)],
                  open(os.path.join(CF, "gallery.json"), "w", encoding="utf-8"), ensure_ascii=False, indent=1)

asyncio.run(main())
