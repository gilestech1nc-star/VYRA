#!/usr/bin/env python3
"""Render the approved VYRA SVG mark into PNG assets for native tooling."""
from pathlib import Path
import cairosvg

source = Path("assets/brand/vyra_mark.svg")
target = Path("assets/brand/vyra_icon.png")
target.parent.mkdir(parents=True, exist_ok=True)
cairosvg.svg2png(url=str(source), write_to=str(target), output_width=1024, output_height=1024)
print(f"Generated {target}")
