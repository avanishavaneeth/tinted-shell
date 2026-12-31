#!/usr/bin/env python3
"""ASCII art maker.
  python3 art.py svg logo.svg [width]   SVG -> braille art (needs rsvg-convert and Pillow)
  python3 art.py text "tint" [font]     text -> ASCII art (needs figlet)
"""
import io, subprocess, sys
def svg(path, width=36):
    from PIL import Image
    png = subprocess.run(["rsvg-convert", "-w", str(width * 2), "-h", str(width * 2), path],
                         check=True, capture_output=True).stdout
    a = Image.open(io.BytesIO(png)).convert("RGBA").getchannel("A")
    bits = ((0,0,1),(0,1,2),(0,2,4),(1,0,8),(1,1,16),(1,2,32),(0,3,64),(1,3,128))
    for y in range(0, a.height, 4):
        line = ""
        for x in range(0, a.width, 2):
            v = sum(b for dx, dy, b in bits if x+dx < a.width and y+dy < a.height and a.getpixel((x+dx, y+dy)) > 100)
            line += chr(0x2800 + v) if v else " "
        print("   " + line.rstrip())
if len(sys.argv) < 3: sys.exit(__doc__)
if sys.argv[1] == "svg": svg(sys.argv[2], int(sys.argv[3]) if len(sys.argv) > 3 else 36)
elif sys.argv[1] == "text": subprocess.run(["figlet", "-f", sys.argv[3] if len(sys.argv) > 3 else "standard", sys.argv[2]], check=True)
else: sys.exit(__doc__)
