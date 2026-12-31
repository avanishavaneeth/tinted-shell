#!/usr/bin/env python3
"""Image of an equation -> LaTeX on stdout (pix2tex, runs locally)."""
import sys
from PIL import Image
from pix2tex.cli import LatexOCR

print(LatexOCR()(Image.open(sys.argv[1]).convert("RGB")))
