"""Prepare the MATLAB screenshots (docs/figures/ss_*.png) for the Word document.

python3 tools/docs/shots.py <repo_root> <work_dir>
Writes downscaled copies (the originals can be >100 Mpixel) and a zoomed crop of
the centre of the full model to <work_dir>/doc_ss_*.png.
"""
import os
import sys
from PIL import Image

Image.MAX_IMAGE_PIXELS = None
root, work = sys.argv[1], sys.argv[2]
src = os.path.join(root, "docs", "figures")


def save(im, name, longest):
    im = im.convert("RGB")
    im.thumbnail((longest, longest), Image.LANCZOS)
    im.save(os.path.join(work, name), optimize=True)


for f in sorted(os.listdir(src)) if os.path.isdir(src) else []:
    if not (f.startswith("ss_") and f.endswith(".png")):
        continue
    im = Image.open(os.path.join(src, f))
    save(im, "doc_" + f, 2400)
    if f == "ss_full_model.png":
        w, h = im.size   # crop: Tel Aviv - Jerusalem - Ashdod (fractions of the full model view)
        box = (round(0.206 * w), round(0.298 * h), round(0.777 * w), round(0.454 * h))
        save(im.crop(box), "doc_ss_full_model_center.png", 2400)
