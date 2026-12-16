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

# crops of single components for chapter 7 (fractions of the screenshot size,
# picked on the R2026 screenshots of tools/doc_screenshots.m)
CROPS = {
    "meas":  ("ss_region_model.png", (2976, 0, 4068, 573), (4300, 4372)),
    "load":  ("ss_region_model.png", (2948, 901, 3577, 1215), (4300, 4372)),
    "src":   ("ss_region_model.png", (2280, 2703, 2566, 3140), (4300, 4372)),
    "brk":   ("ss_region_model.png", (792, 1515, 1665, 2007), (4300, 4372)),
    "line":  ("ss_full_model.png", (3041, 11880, 3840, 12260), (8233, 21131)),
    "trafo": ("ss_full_model.png", (3172, 4890, 4361, 5815), (8233, 21131)),
    "dist":  ("ss_dist_model.png", (596, 1076, 1629, 1542), (3883, 4372)),
}
for name, (f, box, ref) in CROPS.items():
    fp = os.path.join(src, f)
    if not os.path.exists(fp):
        continue
    im = Image.open(fp)
    w, h = im.size
    b = (round(box[0] / ref[0] * w), round(box[1] / ref[1] * h), round(box[2] / ref[0] * w), round(box[3] / ref[1] * h))
    save(im.crop(b), f"crop_{name}.png", 1600)
