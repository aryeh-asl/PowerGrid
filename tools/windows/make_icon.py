"""Draws tools/windows/powergrid.ico: a blue graduation cap with a yellow M.A.

Usage:  python make_icon.py tools/windows/powergrid   (writes .ico and .png)
Needs Pillow (pip install pillow).
"""
import sys
from PIL import Image, ImageDraw, ImageFont
out = sys.argv[1]
S = 1024
img = Image.new('RGBA', (S, S), (0, 0, 0, 0))
d = ImageDraw.Draw(img)
blue, dark, edge = (25, 90, 200, 255), (12, 50, 130, 255), (5, 25, 70, 255)
yellow = (255, 205, 0, 255)
# cap (the part on the head) under the board
d.polygon([(250, 470), (774, 470), (774, 735), (512, 820), (250, 735)], fill=dark, outline=edge, width=14)
# board: diamond in perspective
board = [(512, 150), (980, 395), (512, 640), (44, 395)]
d.polygon(board, fill=blue, outline=edge, width=16)
# tassel: cord from the centre to the right corner, then hanging
d.line([(905, 405), (905, 690)], fill=yellow, width=24)
d.polygon([(905, 660), (860, 860), (950, 860)], fill=yellow, outline=(180, 140, 0, 255))
d.ellipse([(880, 380), (930, 430)], fill=yellow, outline=edge, width=6)
# M.A. in yellow on the board
font = ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf', 205)
txt = 'M.A.'
l, t, r, b = d.textbbox((0, 0), txt, font=font, stroke_width=10)
x = 500 - (r - l) / 2 - l; y = 395 - (b - t) / 2 - t
d.text((x, y), txt, font=font, fill=yellow, stroke_width=10, stroke_fill=edge)
img.save(out + '.png')
img.save(out + '.ico', sizes=[(16, 16), (24, 24), (32, 32), (48, 48), (64, 64), (128, 128), (256, 256)])
