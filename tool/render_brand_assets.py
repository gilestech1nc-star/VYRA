#!/usr/bin/env python3
"""Render the approved VYRA SVG mark into PNG assets for native tooling."""
from pathlib import Path
import cairosvg

source = Path("assets/brand/vyra_mark.svg")
target = Path("assets/brand/vyra_icon.png")
foreground = Path("assets/brand/vyra_adaptive_foreground.svg")
foreground_png = Path("assets/brand/vyra_adaptive_foreground.png")
target.parent.mkdir(parents=True, exist_ok=True)

svg = source.read_text(encoding="utf-8")
cairosvg.svg2png(bytestring=svg.encode(), write_to=str(target), output_width=1024, output_height=1024)

# Adaptive launcher foreground is transparent; Android supplies its own background.
transparent_svg = svg.replace(
    '<rect x="18" y="18" width="476" height="476" rx="112" fill="url(#g)"/>',
    ''
)
foreground.write_text(transparent_svg, encoding="utf-8")
cairosvg.svg2png(url=str(foreground), write_to=str(foreground_png), output_width=1024, output_height=1024)
print(f"Generated {target} and {foreground_png}")
