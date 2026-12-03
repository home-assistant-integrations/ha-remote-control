#!/usr/bin/env python3
"""Generate the app icon sources in assets/icon/.

Writes SVG masters and renders them to 1024 px PNGs with `rsvg-convert`
(brew install librsvg). The PNGs feed `flutter_launcher_icons`
(`dart run flutter_launcher_icons`) and the Linux runner; the Windows
.ico (16-256 px, PNG frames) is packed here because flutter_launcher_icons
writes a single 256 px frame that Windows scales down blurrily.

Variants:
  icon_full.svg        full-bleed square (iOS, Android legacy)
  icon_rounded.svg     macOS-style rounded square with margin + shadow
                       (macOS, Windows, Linux)
  icon_foreground.svg  glyph only, inside the Android adaptive safe zone
  icon_background.svg  gradient only (Android adaptive background)
  icon_monochrome.svg  glyph only, single colour (Android 13 themed icon)

The remote's buttons are cut out of its body with a mask, so the same
geometry works in colour (gradient shows through) and as pure alpha.
"""

import pathlib
import struct
import subprocess
import tempfile

ROOT = pathlib.Path(__file__).resolve().parent.parent
OUT = ROOT / "assets" / "icon"
WINDOWS_ICO = ROOT / "windows" / "runner" / "resources" / "app_icon.ico"
ICO_SIZES = (16, 20, 24, 32, 40, 48, 64, 128, 256)
SIZE = 1024

GRADIENT = """
  <linearGradient id="bg" x1="0" y1="0" x2="1" y2="1">
    <stop offset="0" stop-color="#38BDF8"/>
    <stop offset="1" stop-color="#4338CA"/>
  </linearGradient>"""

# Glyph geometry on a 1024 canvas, centred on (512, 512).
REMOTE_MASK = """
  <mask id="remote" maskUnits="userSpaceOnUse" x="0" y="0" width="1024" height="1024">
    <rect x="367" y="330" width="290" height="600" rx="110" fill="#fff"/>
    <!-- d-pad ring -->
    <circle cx="512" cy="510" r="104" fill="#000"/>
    <!-- arrows on the ring -->
    <path d="M512 422 l22 26 h-44 z" fill="#fff"/>
    <path d="M512 598 l22 -26 h-44 z" fill="#fff"/>
    <path d="M424 510 l26 22 v-44 z" fill="#fff"/>
    <path d="M600 510 l-26 22 v-44 z" fill="#fff"/>
    <!-- OK button with a house -->
    <circle cx="512" cy="510" r="50" fill="#fff"/>
    <path d="M512 480 l-30 26 h9 v26 h42 v-26 h9 z" fill="#000"/>
    <!-- buttons -->
    <circle cx="437" cy="690" r="26" fill="#000"/>
    <circle cx="512" cy="690" r="26" fill="#000"/>
    <circle cx="587" cy="690" r="26" fill="#000"/>
    <circle cx="437" cy="772" r="26" fill="#000"/>
    <circle cx="512" cy="772" r="26" fill="#000"/>
    <circle cx="587" cy="772" r="26" fill="#000"/>
  </mask>"""


def _glyph(fill: str) -> str:
    """Remote body plus signal arcs, in one colour."""
    arcs = []
    for r, opacity in ((80, 1.0), (145, 0.8), (210, 0.6)):
        # Arc over the remote's top, +-45 degrees from vertical.
        dx = dy = r * 0.7071
        cx, cy = 512, 330
        arcs.append(
            f'<path d="M{cx - dx:.1f} {cy - dy:.1f} A{r} {r} 0 0 1 '
            f'{cx + dx:.1f} {cy - dy:.1f}" fill="none" stroke="{fill}" '
            f'stroke-width="36" stroke-linecap="round" opacity="{opacity}"/>'
        )
    return (
        f'<rect x="367" y="330" width="290" height="600" rx="110" '
        f'fill="{fill}" mask="url(#remote)"/>\n    ' + "\n    ".join(arcs)
    )


def _placed(fill: str, scale: float, dy: float = 0.0) -> str:
    """Glyph scaled about the canvas centre; dy re-centres it optically."""
    t = f"translate(512 {512 + dy}) scale({scale}) translate(-512 -512)"
    return f'<g transform="{t}">\n    {_glyph(fill)}\n  </g>'


def _svg(body: str, defs: str = "") -> str:
    """Wrap body in a 1024 px SVG document with the shared mask."""
    return (
        f'<svg xmlns="http://www.w3.org/2000/svg" width="{SIZE}" height="{SIZE}" '
        f'viewBox="0 0 {SIZE} {SIZE}">\n<defs>{defs}{REMOTE_MASK}\n</defs>\n  {body}\n</svg>\n'
    )


def variants() -> dict[str, str]:
    """All icon variants by file stem."""
    full = _svg(
        '<rect width="1024" height="1024" fill="url(#bg)"/>\n  '
        + _placed("#FFFFFF", 0.86, -10),
        GRADIENT,
    )

    shadow = """
  <filter id="shadow" x="-10%" y="-10%" width="120%" height="130%">
    <feDropShadow dx="0" dy="12" stdDeviation="14" flood-color="#000" flood-opacity="0.30"/>
  </filter>"""
    # macOS Big Sur grid: 824 px rounded square, 100 px margin, radius ~185.
    rounded = _svg(
        '<rect x="100" y="100" width="824" height="824" rx="185" '
        'fill="url(#bg)" filter="url(#shadow)"/>\n  '
        + _placed("#FFFFFF", 0.86 * 824 / 1024, -8),
        GRADIENT + shadow,
    )

    # Adaptive icons: flutter_launcher_icons wraps these in a 16 % inset, so
    # the PNG maps to the 72 dp visible area; 0.85 keeps the glyph inside the
    # 66 dp safe circle.
    foreground = _svg(_placed("#FFFFFF", 0.85, -8))
    monochrome = _svg(_placed("#000000", 0.85, -8))
    background = _svg('<rect width="1024" height="1024" fill="url(#bg)"/>', GRADIENT)

    return {
        "icon_full": full,
        "icon_rounded": rounded,
        "icon_foreground": foreground,
        "icon_monochrome": monochrome,
        "icon_background": background,
    }


def _render(svg_path: pathlib.Path, size: int, png_path: pathlib.Path) -> None:
    subprocess.run(
        ["rsvg-convert", "-w", str(size), "-h", str(size),
         "-o", str(png_path), str(svg_path)],
        check=True,
    )


def write_ico(svg_path: pathlib.Path, ico_path: pathlib.Path) -> None:
    """Pack PNG renders of svg_path at ICO_SIZES into one .ico file."""
    with tempfile.TemporaryDirectory() as tmp:
        frames = []
        for size in ICO_SIZES:
            png = pathlib.Path(tmp) / f"{size}.png"
            _render(svg_path, size, png)
            frames.append((size, png.read_bytes()))
    header = struct.pack("<HHH", 0, 1, len(frames))
    offset = len(header) + 16 * len(frames)
    entries, data = b"", b""
    for size, png in frames:
        dim = 0 if size >= 256 else size  # 0 means 256 in ICONDIRENTRY
        entries += struct.pack("<BBBBHHII", dim, dim, 0, 0, 1, 32, len(png), offset)
        data += png
        offset += len(png)
    ico_path.write_bytes(header + entries + data)


def main() -> None:
    """Write every variant as SVG and render it to PNG."""
    OUT.mkdir(parents=True, exist_ok=True)
    for name, svg in variants().items():
        svg_path = OUT / f"{name}.svg"
        svg_path.write_text(svg)
        _render(svg_path, SIZE, OUT / f"{name}.png")
        print(f"wrote {name}.svg / {name}.png")
    write_ico(OUT / "icon_rounded.svg", WINDOWS_ICO)
    print(f"wrote {WINDOWS_ICO.relative_to(ROOT)}")


if __name__ == "__main__":
    main()
