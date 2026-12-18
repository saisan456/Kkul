#!/usr/bin/env python3
"""Usage: tools/trail/jeju-wide.py, then tools/trail/make-art.py jeju.

Widens the approved Jeju board to 1760 wide. The board keeps its coordinates (viewBox starts at -540); the view looks
west from the Udo shore. The left (south) side carries the sea past Seongsan Ilchulbong's cliff to Seopjikoji's low
headland, with its white lighthouse and the lone Seonbawi rock; the right (north) side carries the coastal plain on
past Seongsan-ri through Jongdal-ri's houses and the wind turbines of the northeast coast, below a row of oreum
with Darangshi's flat crater top. On the Udo shore: a haenyeo's bulteok and a second choga with its jeongnang, and
along the trail tangerine trees, basalt walls, bangsatap, dol hareubang, Jeju horses and silver grass."""
import os
import random
import re

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..', 'Inspiration', 'grammar-trail')
SRC = os.path.join(ROOT, '10-jeju-trail.svg')
OUT = os.path.join(ROOT, '10-jeju-trail-wide.svg')
L, R = -540, 1220
WW = R - L
rng = random.Random(7)


def num(v):
    return ('%.1f' % v).rstrip('0').rstrip('.')


svg = open(SRC).read()
LINES = svg.split('\n')


def group(start):
    """The board's whole group that opens with `start`, nested groups and all."""
    i = svg.index(start)
    depth, pos = 0, i
    for m in re.finditer(r'<g[ >]|</g>', svg[i:]):
        depth += -1 if m.group(0) == '</g>' else 1
        if depth == 0:
            return svg[i:i + m.end()]
    raise ValueError(start)


def between(start, end):
    i = svg.index(start)
    return svg[i:svg.index(end, i)]


TREE = group('<g transform="translate(70 850) scale(1.0)">')
TREE = TREE[TREE.index('>') + 1:-len('</g>')]
HAREUBANG = group('<g transform="translate(486 1150) scale(0.9 0.9)">')
HAREUBANG = HAREUBANG[HAREUBANG.index('>') + 1:-len('</g>')]
HORSE = group('<g transform="translate(128 1238) scale(1.1 1.1)">')
HORSE = HORSE[HORSE.index('>') + 1:-len('</g>')]
GRASS = between('<path class="eb" d="M626 1180', '<path class="eb" d="M430 1190')
CHOGA = group('<g transform="translate(476 788)">').replace('id="roof"', 'id="roof2"').replace('url(#roof)', 'url(#roof2)')
JEONGNANG = between('<path class="post" d="M560 838', '<g transform="translate(650 790) scale(0.62)">')
HAENYEO = group('<g transform="translate(486 640)">')
ROCKS = between('<path class="rk1" d="M-28.4 677.3', '<path class="sh" d="M-10 713.6')
SHORE = between('<path class="sh" d="M-10 713.6', '<g transform="translate(36 764) scale(0.86)">')


def tree(x, y, s=1.0, flip=False):
    return f'<g transform="translate({num(x)} {num(y)}) scale({-s if flip else s} {s})">{TREE}</g>'


def hareubang(x, y, s=1.0, flip=False):
    return f'<g transform="translate({num(x)} {num(y)}) scale({-s if flip else s} {s})">{HAREUBANG}</g>'


def horse(x, y, s=1.0, flip=False):
    return f'<g transform="translate({num(x)} {num(y)}) scale({-s if flip else s} {s})">{HORSE}</g>'


def grass(x, y, s=1.0):
    """The board's silver grass clump, its foot moved from (626, 1180) to (x, y)."""
    return f'<g transform="translate({num(x)} {num(y)}) scale({s}) translate(-626 -1180)">{GRASS}</g>'


def wall(x0, y0, x1, y1, rows=3):
    """A dry basalt wall: rows of dark round stones, the top row a little shorter."""
    out = ['<g>', f'<path class="sh" d="M{x0} {y0 + 3}L{x1} {y1 + 3}" stroke-width="6" stroke="currentColor" opacity="0"/>']
    n = int(((x1 - x0) ** 2 + (y1 - y0) ** 2) ** .5 / 10) + 1
    for r in range(rows):
        for k in range(n - r):
            t = (k + .5 * r + .25) / n
            x, y = x0 + (x1 - x0) * t, y0 + (y1 - y0) * t - r * 6.5
            rx, ry = 5 + rng.random() * 2, 3.6 + rng.random() * 1.2
            out.append(f'<ellipse class="bs{rng.choice((1, 2, 2, 3))}" cx="{num(x)}" cy="{num(y)}" rx="{num(rx)}" ry="{num(ry)}" transform="rotate({num(rng.uniform(-14, 14))} {num(x)} {num(y)})"/>')
    return ''.join(out) + '</g>'


def bangsatap(x, y, s=1.0):
    """A bangsatap: a cone of stacked basalt raised against bad luck, a little stone bird on top."""
    out = [f'<g transform="translate({x} {y}) scale({s})"><ellipse class="sh" cx="4" cy="2" rx="34" ry="6"/>']
    for r, (w, cy) in enumerate(((30, -4), (27, -12), (24, -20), (21, -28), (18, -36), (15, -43), (12, -50), (9, -56))):
        k = max(2, int(w / 6))
        for j in range(k):
            cx = -w + (2 * w) * (j + .5) / k
            out.append(f'<ellipse class="bs{rng.choice((1, 2, 3))}" cx="{num(cx)}" cy="{cy}" rx="{num(w / k + 1.5)}" ry="4.6"/>')
    out.append('<path class="bs3" d="M-6 -60Q-4 -70 4 -70Q10 -72 12 -66L8 -64Q6 -60 -6 -60Z"/><circle class="bs1" cx="9" cy="-68" r="1"/></g>')
    return ''.join(out)


def bulteok(cx, cy):
    """A haenyeo's bulteok: a low ring of piled basalt where divers change and warm by a fire, a float and net by the gap."""
    out = ['<g>', f'<ellipse class="sh" cx="{cx}" cy="{cy + 4}" rx="80" ry="18"/>', f'<ellipse class="g3" cx="{cx}" cy="{cy}" rx="62" ry="13"/>']
    import math
    for half in (0, 1):  # the back of the ring, then the front with its gap
        for row in range(3):
            for k in range(22):
                a = math.pi * (k + .5 * (row % 2)) / 22 + (math.pi if half == 0 else 0)
                if half == 1 and abs(math.cos(a)) < .2:
                    continue
                x, y = cx + 70 * math.cos(a), cy + 16 * math.sin(a) - row * 6
                out.append(f'<ellipse class="bs{rng.choice((1, 2, 2, 3))}" cx="{num(x)}" cy="{num(y)}" rx="6.5" ry="4.4" transform="rotate({num(rng.uniform(-12, 12))} {num(x)} {num(y)})"/>')
    out.append(f'<g transform="translate({cx + 92} {cy + 2})"><path class="net" d="M-8 0L-10 -26Q0 -32 10 -26L8 0Z" opacity=".8"/>'
               '<path class="netl" d="M-9 -8H9M-9 -16H9M-3 0L-2 -28M3 0L2 -28" stroke-width="1" fill="none"/><circle class="tw" cx="0" cy="-34" r="10"/><path class="twh" d="M-6 -38A7 7 0 0 1 2 -42A9 9 0 0 0 -6 -35Z"/></g>')
    return ''.join(out) + '</g>'


def turbine(x, y, h, angle):
    """A wind turbine on the northeast coast: a slim white tower and three blades."""
    blade = 'M-1.6 0L-0.6 -{l}Q0 -{l2} 0.8 -{l}L1.6 0Z'.format(l=h * .44, l2=h * .46)
    return (f'<g><path class="vh1" d="M{x - 2.4} {y}L{x - 1.2} {y - h}H{x + 1.2}L{x + 2.4} {y}Z"/><path class="vh2" d="M{x} {y}V{y - h}H{x + 1.2}L{x + 2.4} {y}Z"/>'
            f'<rect class="vh1" x="{x - 2}" y="{y - h - 3}" width="7" height="5" rx="2"/>'
            + ''.join(f'<path class="vh1" transform="translate({x} {y - h}) rotate({angle + k * 120})" d="{blade}"/>' for k in range(3))
            + f'<circle class="vh2" cx="{x}" cy="{y - h}" r="2"/></g>')


def village(houses):
    out = []
    for x, y, w, h, roof in houses:
        out.append(f'<rect class="vh1" x="{x}" y="{y - h}" width="{w}" height="{h}"/><rect class="vh2" x="{num(x + w * .72)}" y="{y - h}" width="{num(w * .28)}" height="{h}"/>'
                   f'<rect class="{roof}" x="{x - .5}" y="{y - h - 2}" width="{w + 1}" height="2.4"/><rect class="vw" x="{x + 2}" y="{num(y - h * .6)}" width="2.4" height="2.4"/>')
    return ''.join(out)


def seopjikoji():
    """Seopjikoji: a low grassy headland reaching into the sea, its white lighthouse on the rise, Seonbawi standing offshore."""
    return ('<g><path class="sgg" d="M-560 606V574C-500 566 -440 560 -380 556C-330 552 -290 554 -260 562C-230 570 -200 584 -170 594L-150 606Z"/>'
            '<path class="sgs" d="M-260 562C-230 570 -200 584 -170 594L-150 606H-210C-220 590 -236 574 -260 562Z"/>'
            '<path class="sgl" d="M-560 574C-500 566 -440 560 -380 556C-330 552 -290 554 -260 562L-262 566C-300 558 -340 558 -380 560C-440 564 -500 570 -560 578Z"/>'
            '<path class="rk1" d="M-560 606V600C-450 598 -300 600 -170 598L-150 606Z"/>'
            '<path class="bwl" d="M-346 556L-344 520H-334L-332 556Z"/><rect class="vh2" x="-338" y="520" width="6" height="36"/>'
            '<rect class="rk1" x="-348" y="514" width="18" height="7" rx="1.5"/><rect class="pap" x="-344" y="508" width="10" height="7"/>'
            '<path class="rk1" d="M-348 508Q-339 500 -330 508Z"/><circle class="glow" cx="-339" cy="511" r="14"/>'
            '<path class="vh1" d="M-420 556L-418 546H-404L-402 556Z"/><path class="vr2" d="M-422 546L-411 540L-400 546Z"/>'
            '<path class="rk1" d="M-118 606L-114 572Q-108 560 -100 566L-96 584L-92 606Z"/><path class="rk2" d="M-114 572Q-108 560 -100 566L-104 606H-118Z"/>'
            '<rect class="foam" x="-132" y="604" width="50" height="2.5" rx="1.25"/><rect class="foam" x="-560" y="608" width="420" height="2.5" rx="1.25" opacity=".7"/></g>')


# Canvas
svg = svg.replace('width="680" height="1400" viewBox="0 0 680 1400"', f'width="{WW}" height="1400" viewBox="{L} 0 {WW} 1400"', 1)
svg = svg.replace('<rect x="0" y="0" width="680" height="1400" rx="16"/>', f'<rect x="{L}" y="0" width="{WW}" height="1400" rx="16"/>', 1)
for c, y, h in (('s1', 0, 250), ('s2', 240, 150), ('s3', 380, 200)):
    svg = svg.replace(f'<rect class="{c}" x="0" y="{y}" width="680" height="{h}"/>', f'<rect class="{c}" x="{L}" y="{y}" width="{WW}" height="{h}"/>', 1)
svg = svg.replace('<title>Kkul on the Jeju trail</title>', '<title>Jeju trail, wide</title>', 1)

# Sky: long clouds, birds, night stars.
STAR = 'M0 -5L1.2 -1.2L5 0L1.2 1.2L0 5L-1.2 1.2L-5 0L-1.2 -1.2Z'
sky = [f'<path class="star" transform="translate({x} {y}) scale({s})" d="{STAR}"/>' for x, y, s in (
    (-480, 60, .8), (-350, 140, .6), (-200, 40, 1), (-80, 220, .6), (760, 70, .8), (890, 180, .6), (1030, 50, 1), (1160, 150, .7))]
sky += [f'<rect class="cl" x="{x}" y="{y}" width="{w}" height="18" rx="9"/><rect class="cls" x="{x + w * .057:.1f}" y="{y + 11.16}" width="{w * .886:.1f}" height="6.84" rx="3.42"/>'
        for x, y, w in ((-480, 180, 200), (-300, 330, 150), (-150, 100, 170), (780, 120, 210), (940, 290, 170), (1080, 200, 140))]
sky += [f'<path class="birds" transform="translate({x} {y}) scale({s})" d="M-8 0Q-4 -5 0 0Q4 -5 8 0" fill="none" stroke-width="1.8" stroke-linecap="round"/>'
        for x, y, s in ((-220, 260, 1), (-196, 274, .7), (-246, 280, .6), (860, 230, 1), (884, 244, .7))]
svg = svg.replace('<path class="hl" d=', ''.join(sky) + '\n<path class="hl" d=', 1)

# Hallasan's long slopes and the oreum both ways.
svg = svg.replace('<path class="hl" d="M-20 548L-20 528C100 518', '<path class="hl" d="M-560 548V536C-400 534 -200 530 -20 528C100 518', 1)
svg = svg.replace('C562 448 612 464 700 488V548Z"/>', 'C562 448 612 464 700 488C800 512 1000 530 1240 536V548Z"/>', 1)
svg = svg.replace('<path class="ml" d="M-20 560V520C10 520',
                  '<path class="ml" d="M-560 560V532C-520 530 -500 516 -470 514C-440 514 -425 526 -410 530L-330 532C-300 520 -280 512 -250 514C-225 516 -215 526 -200 530L-60 528C-40 524 -30 520 -20 520C10 520', 1)
svg = svg.replace('C652 502 666 514 700 522V560Z"/>',
                  'C652 502 666 514 700 522C740 528 770 512 800 508C830 506 850 520 870 526C900 516 920 498 944 494L978 494C1000 498 1014 516 1034 524L1100 526'
                  'C1130 514 1160 506 1190 510C1210 512 1224 518 1240 522V560Z"/>', 1)
svg = svg.replace('<path class="ml2" d="M-20 560V542C120', '<path class="ml2" d="M-560 560V544C-380 544 -200 542 -20 542C120', 1)
svg = svg.replace('C560 538 640 540 700 542V560Z"/>', 'C560 538 640 540 700 542C900 544 1100 544 1240 544V560Z"/>', 1)
oreum_shade = '<path class="hl2" d="M944 494L978 494C988 496 996 502 1002 508L994 512H952Z"/>'
svg = svg.replace('<rect class="sea1"', oreum_shade + '<rect class="sea1"', 1)

# The sea across the whole width.
svg = svg.replace('<rect class="sea1" x="0" y="546" width="680" height="64"/><rect class="sea2" x="0" y="606" width="680" height="90"/>',
                  f'<rect class="sea1" x="{L}" y="546" width="{WW}" height="64"/><rect class="sea2" x="{L}" y="606" width="{WW}" height="90"/>', 1)
sea = ''.join(f'<rect class="foam" x="{x}" y="{y}" width="{w}" height="2.5" rx="1.25" opacity=".55"/>' for x, y, w in (
    (-480, 630, 40), (-300, 650, 30), (-140, 626, 46), (-420, 680, 34), (760, 624, 40), (900, 650, 30), (1060, 632, 46), (1160, 670, 34), (820, 676, 26)))
svg = svg.replace('<path class="sgg" d="M180 606', sea + seopjikoji() + '\n<path class="sgg" d="M180 606', 1)

# The coastal plain runs on north: Jongdal-ri's houses and the wind turbines.
PLAIN = 'M180 606L190 592C280 584 370 570 440 562C520 554 600 552 700 550V570C650 576 600 584 570 592C552 598 540 604 534 610Z'
WIDE_PLAIN = 'M180 606L190 592C280 584 370 570 440 562C520 554 600 552 700 550C900 546 1060 548 1240 548V574C1060 574 900 572 700 572C650 576 600 584 570 592C552 598 540 604 534 610Z'
svg = svg.replace(PLAIN, WIDE_PLAIN)
north = (village([(812, 566, 9, 7, 'vr1'), (824, 568, 10, 8, 'vr2'), (838, 566, 8, 6, 'vr3'), (930, 564, 10, 8, 'vr2'), (944, 566, 9, 7, 'vr1'),
                    (956, 563, 11, 8, 'vr3'), (970, 566, 9, 7, 'vr2'), (1090, 566, 10, 7, 'vr1'), (1104, 568, 9, 7, 'vr3')])
         + turbine(760, 566, 64, 10) + turbine(880, 562, 72, 50) + turbine(1030, 562, 66, 85) + turbine(1170, 566, 60, 30))
svg = svg.replace('<path class="bwl" d="M520 604', north + '\n<path class="bwl" d="M520 604', 1)

# The Udo shore: basalt and foam carry on both ways.
svg = svg.replace('<path class="g1" d="M-10 676C80 668 180 672 260 668C360 662 460 670 560 664C620 660 660 664 690 666V1410H-10Z"/>',
                  f'<path class="g1" d="M{L} 672C-380 668 -200 678 -10 676C80 668 180 672 260 668C360 662 460 670 560 664C620 660 660 664 690 666C850 670 1050 662 {R} 668V1410H{L}Z"/>', 1)
svg = svg.replace('<path class="foams" d="M-10 672C',
                  f'<path class="foams" d="M{L - 10} 668C-380 664 -200 674 -10 672" fill="none" stroke-width="3" stroke-linecap="round"/>'
                  f'<path class="foams" d="M690 662C850 666 1050 658 {R + 10} 664" fill="none" stroke-width="3" stroke-linecap="round"/><path class="foams" d="M-10 672C', 1)
svg = svg.replace(SHORE, f'<g transform="translate(-700 2)">{ROCKS}{SHORE}</g><g transform="translate(700 -4)">{ROCKS}{SHORE}</g>' + SHORE, 1)
svg = svg.replace('<g transform="translate(486 640)">', f'<g transform="translate(-400 0)">{HAENYEO}</g><g transform="translate(486 640)">', 1)

# Props on the ground, each wrapped whole so the ground strip keeps or drops it in one piece.
props = []
for cx, cy, rx, ry in ((-420, 900, 180, 50), (-140, 1100, 200, 58), (-430, 1290, 170, 46), (960, 960, 180, 52), (1100, 1200, 160, 52), (840, 1330, 150, 44)):
    props.append(f'<g><ellipse class="g2" cx="{cx}" cy="{cy}" rx="{rx}" ry="{ry}"/><ellipse class="g3" cx="{cx - 20}" cy="{cy + 22}" rx="{int(rx * .6)}" ry="{int(ry * .6)}"/></g>')
# West: a bulteok by the shore, an orchard behind its wall, a bangsatap, hareubang, a horse, silver grass.
props.append(bulteok(-300, 734))
props += [wall(-540, 1000, -260, 990), tree(-500, 970, .9), tree(-420, 960, .85), tree(-340, 975, .9), tree(-460, 880, .8, flip=True), tree(-380, 875, .75)]
props += [bangsatap(-120, 900), hareubang(-80, 1220, .9, flip=True), horse(-400, 1200), wall(-300, 1330, -40, 1350), grass(-200, 1100, .9), grass(-30, 1020, .8),
          grass(-500, 1360, .9), grass(-250, 1250, .85), tree(-150, 1340, .8)]
# East: a second choga with its jeongnang, an orchard, a bangsatap, hareubang, a horse, silver grass.
props.append(f'<g><g transform="translate(440 -12)">{CHOGA}{JEONGNANG}</g>{wall(860, 840, 1220, 836)}</g>')
props += [tree(820, 1020, .9), tree(900, 1030, .85, flip=True), tree(980, 1018, .9), wall(780, 1060, 1040, 1066), bangsatap(1150, 1000, .9),
          hareubang(1120, 1240, 1.0), hareubang(1060, 1236, .85, flip=True), horse(880, 1250, .95, flip=True), grass(800, 1160, .9), grass(1180, 1120, .85),
          grass(960, 1370, .9), wall(1000, 1380, 1220, 1372), grass(760, 1340, .8)]
svg = svg.replace('<g transform="translate(36 764) scale(0.86)">', '\n'.join(props) + '\n<g transform="translate(36 764) scale(0.86)">', 1)

# The board's own walls and grass clumps are loose runs of stones and blades; wrap each run so the ground strip
# keeps or drops it whole, and lift the one patch that crossed the bottom edge.
svg = svg.replace('<ellipse class="g3" cx="680" cy="1380" rx="140" ry="40"/>', '<ellipse class="g3" cx="680" cy="1350" rx="140" ry="40"/>', 1)
svg = svg.replace('<ellipse class="g3" cx="40" cy="1360" rx="160" ry="44"/>', '<ellipse class="g3" cx="40" cy="1346" rx="160" ry="40"/>', 1)
out, run = [], None


def clump_start(line):
    return line.startswith('<path class="eb"') and line.count('M') > 1


for line in svg.split('\n'):
    wall_start = line.startswith('<path class="sh" d=') and 'opacity="0"' in line
    if run is not None:
        kind = run[0]
        if kind == 'wall' and line.startswith('<ellipse class="bs'):
            run[1].append(line)
            continue
        if kind == 'grass' and (line.startswith('<path class="eb"') or line.startswith('<path class="ep')) and not clump_start(line):
            run[1].append(line)
            continue
        out.append('<g>' + ''.join(run[1]) + '</g>')
        run = None
    if wall_start:
        run = ('wall', [line])
    elif clump_start(line):
        run = ('grass', [line])
    else:
        out.append(line)
if run is not None:
    out.append('<g>' + ''.join(run[1]) + '</g>')
svg = '\n'.join(out)

open(OUT, 'w').write(svg)
print('wrote', os.path.normpath(OUT))
