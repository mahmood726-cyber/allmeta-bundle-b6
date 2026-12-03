"""totif.py - the only post-processing of the captured panels: stack each figure's panels vertically with a panel letter,
cap the width at 3000 px, and save PNG (for the Word file) and RGB TIFF with LZW compression at 300 dpi; then re-open every
TIFF with Pillow and verify mode, compression and resolution.   python figures/totif.py   (run from the archive root)"""
from PIL import Image, ImageDraw, ImageFont
import json, os, sys

FIGS = {"figure1": ["fig1a.png", "fig1b.png"], "figure2": ["fig2a.png", "fig2b.png"]}
MAXW = 3000
out = {}
for name, panels in FIGS.items():
    ims = [Image.open(os.path.join("figures", p)).convert("RGB") for p in panels]
    w = max(i.width for i in ims)
    label_h = 90
    canvas = Image.new("RGB", (w, sum(i.height + label_h for i in ims)), "white")
    draw = ImageDraw.Draw(canvas)
    try:
        font = ImageFont.truetype("arialbd.ttf", 64)
    except OSError:
        font = ImageFont.load_default()
    y = 0
    for k, im in enumerate(ims):
        draw.text((10, y + 10), "ABCDEFGH"[k], fill="black", font=font)
        canvas.paste(im, (0, y + label_h))
        y += im.height + label_h
    if canvas.width > MAXW:
        canvas = canvas.resize((MAXW, round(canvas.height * MAXW / canvas.width)), Image.LANCZOS)
    canvas.save(os.path.join("figures", name + ".png"), dpi=(300, 300))
    canvas.save(os.path.join("figures", name + ".tif"), compression="tiff_lzw", dpi=(300, 300))
    t = Image.open(os.path.join("figures", name + ".tif"))
    info = {"mode": t.mode, "compression": t.info.get("compression"), "dpi": [round(float(d)) for d in t.info.get("dpi", (0, 0))],
            "size": list(t.size)}
    ok = info["mode"] == "RGB" and info["compression"] == "tiff_lzw" and min(info["dpi"]) >= 300
    info["ok"] = ok
    out[name] = info
    print(name, info)
json.dump(out, open(os.path.join("figures", "tiff-check.json"), "w"), indent=2)
sys.exit(0 if all(v["ok"] for v in out.values()) else 1)
