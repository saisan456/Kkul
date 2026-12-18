#!/usr/bin/env python3
"""Makes the grammar trail's art from the approved boards in Inspiration/grammar-trail.

For each region it writes into Resources/Trail/:
  <region>-scene-light.png / -dark.png   the board without its checkpoints and Kkul, square corners
  <region>-ground-light.png / -dark.png  a strip of that region's ground with the props that sit wholly
                                         inside it, repeated under the scene for longer trails

A board is 680 wide, or wider when its viewBox starts left of 0 (a wide board keeps the 680 board's
coordinates in its middle). The app centers the trail column on the art either way.

Everything is drawn by macOS's own SVG engine (tools/trail/render.swift), at 2x.
Usage: tools/trail/make-art.py
"""
import os
import re
import subprocess
import sys
import tempfile
import xml.etree.ElementTree as ET

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, '..', '..'))
BOARDS = os.path.join(ROOT, 'Inspiration', 'grammar-trail')
OUT = os.path.join(ROOT, 'Resources', 'Trail')
RENDER = os.path.join(tempfile.gettempdir(), 'kkul-trail-render')
REGIONS = [('seoul', '05-seoul-trail-wide'), ('bukhansan', '06-bukhansan-trail-wide'), ('jeonju', '07-jeonju-trail-wide'),
           ('gyeongju', '08-gyeongju-trail-wide'), ('busan', '09-busan-trail-wide'), ('jeju', '10-jeju-trail-wide')]
H = 1400
# The ground strip: from just under where the first checkpoint sits to the board's bottom.
G0, G1 = 740, 1400
# Parts of a bigger thing that would float alone in the strip: Jeju's jeongnang gate (its house stays above).
LEAVE_OUT = {'jeju': [(540, 770, 650, 850)]}
NS = 'http://www.w3.org/2000/svg'
ET.register_namespace('', NS)


def mode(svg, dark):
    """The SVG for one appearance: CoreSVG ignores media queries and attribute selectors."""
    svg = re.sub(r'@media[^{]*\{(?:[^{}]*\{[^}]*\})*[^{}]*\}', '', svg)
    if dark:
        return svg.replace('[data-mode="dark"] ', '')
    return re.sub(r'\[data-mode="dark"\] [^{]*\{[^}]*\}', '', svg)


def render(svg_text, out, w, h):
    with tempfile.NamedTemporaryFile('w', suffix='.svg', delete=False) as f:
        f.write(svg_text)
    subprocess.run([RENDER, f.name, out, str(w), str(h)], check=True)
    os.remove(f.name)


def without_trail(svg):
    """Cuts the checkpoints and Kkul (everything from the first checkpoint's shadow on) and the rounded frame."""
    start = svg.index('<ellipse class="sh" cx="345" cy="787"')
    comment = svg.rfind('<!-- trail -->', 0, start)
    if comment != -1 and svg[comment:start].strip() == '<!-- trail -->':
        start = comment
    end = svg.rindex('</g>')
    svg = svg[:start] + svg[end:]
    return svg.replace('<g clip-path="url(#fr)">', '<g id="board">', 1)


def view_box(svg):
    """The board's left edge and width."""
    vx, _, vw, _ = (float(v) for v in re.search(r'viewBox="([^"]+)"', svg).group(1).split())
    return int(vx), int(vw)


def ground(svg, leave_out=()):
    """The ground strip G0…G1: the ground's own color with every element that lies wholly inside it."""
    vx, W = view_box(svg)
    root = ET.fromstring(svg)
    main = next(c for c in root if c.tag == f'{{{NS}}}g')
    head = svg[:svg.index('<g id="board">')]
    children = list(main)
    boxes = {}
    with tempfile.TemporaryDirectory() as tmp:
        files = []
        for i, child in enumerate(children):
            # Clip paths and other definitions stay with every piece, so groups that use them still draw.
            for dark in (False, True):
                path = os.path.join(tmp, f'{i}-{int(dark)}.svg')
                with open(path, 'w') as f:
                    f.write(mode(head, dark) + '<g>' + ET.tostring(child, encoding='unicode') + '</g></svg>')
                files.append(path)
        out = subprocess.run([RENDER, '--bbox', str(W // 4), str(H // 4)] + files, check=True, capture_output=True,
                             text=True).stdout
        for line in out.splitlines():
            path, *rest = line.split(' ')
            i = int(os.path.basename(path).split('-')[0])
            if rest[0] == '-':
                continue
            x0, y0, x1, y1 = (int(v) * 4 for v in rest)
            x0, x1 = x0 + vx, x1 + vx
            b = boxes.get(i)
            boxes[i] = (min(b[0], x0), min(b[1], y0), max(b[2], x1), max(b[3], y1)) if b else (x0, y0, x1, y1)
    # The ground itself: the last element that covers the whole strip.
    base = None
    for i, child in enumerate(children):
        b = boxes.get(i)
        if b and b[0] <= vx and b[2] >= vx + W and b[1] <= G0 and b[3] >= G1:
            base = child
    keep = [c for i, c in enumerate(children)
            if (b := boxes.get(i)) and b[1] >= G0 + 4 and b[3] <= G1 - 4 and c is not base
            and not any(b[0] < x1 and b[2] > x0 and b[1] < y1 and b[3] > y0 for x0, y0, x1, y1 in leave_out)]
    pieces = ''.join(ET.tostring(c, encoding='unicode') for c in keep)
    cls = base.get('class')
    return (head.replace(f'height="{H}"', f'height="{G1 - G0}"').replace(f'viewBox="{vx} 0 {W} {H}"', f'viewBox="{vx} 0 {W} {G1 - G0}"')
            + f'<g><rect class="{cls}" x="{vx}" y="0" width="{W}" height="{G1 - G0}"/>'
            + f'<g transform="translate(0 {-G0})">{pieces}</g></g></svg>'), len(keep)


def main():
    if not os.path.exists(RENDER):
        subprocess.run(['swiftc', '-O', os.path.join(HERE, 'render.swift'), '-o', RENDER], check=True)
    os.makedirs(OUT, exist_ok=True)
    only = set(sys.argv[1:])
    for slug, board in REGIONS:
        if only and slug not in only:
            continue
        svg = without_trail(open(os.path.join(BOARDS, board + '.svg')).read())
        strip, count = ground(svg, LEAVE_OUT.get(slug, ()))
        W = view_box(svg)[1]
        for dark in (False, True):
            name = 'dark' if dark else 'light'
            render(mode(svg, dark), os.path.join(OUT, f'{slug}-scene-{name}.png'), W * 2, H * 2)
            render(mode(strip, dark), os.path.join(OUT, f'{slug}-ground-{name}.png'), W * 2, (G1 - G0) * 2)
        print(f'{slug}: scene and ground, {W} wide ({count} props)')


main()
