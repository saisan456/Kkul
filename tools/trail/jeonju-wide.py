#!/usr/bin/env python3
"""Usage: tools/trail/jeonju-wide.py, then tools/trail/make-art.py jeonju.

Widens the approved Jeonju board to 1760 wide. The board keeps its coordinates (viewBox starts at -540); the
view looks north over the Hanok Village, so the left (west) side carries on past Pungnammun to Jeonju Gaeksa's
hall and the Nambu Market night stalls, and the right (east) side past Omokdae to the little houses of Jaman
Mural Village, Hanbyeokdang on its bluff, and Jeonjucheon with the Namcheongyo bridge and its Cheongyeonru
pavilion. The hanok rows and the lantern string run the whole width."""
import os
import re

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..', 'Inspiration', 'grammar-trail')
SRC = os.path.join(ROOT, '07-jeonju-trail.svg')
OUT = os.path.join(ROOT, '07-jeonju-trail-wide.svg')
L, R = -540, 1220
WW = R - L

NEW = {
    'wa': ('#C99DBA', '#2E3058'), 'wa2': ('#F4D3C8', '#4C4C7A'),
    'pr1': ('#E59A3A', '#8A5A2A'), 'pr2': ('#B5577A', '#5E2E48'), 'pr3': ('#F3D9A8', '#6A5A70'),
    'jm1': ('#F6E3C6', '#463E5E'), 'jm2': ('#EDB79E', '#563E56'), 'jm3': ('#D8A7C0', '#3E4266'),
    'rk': ('#B07A8C', '#2A2A48'), 'rk2': ('#94627A', '#21223E'),
}


def num(v):
    return ('%.2f' % v).rstrip('0').rstrip('.')


svg = open(SRC).read()


def line_with(prefix):
    i = svg.index(prefix)
    return svg[i:svg.index('\n', i)]


MYRTLE = re.search(r'<g transform="translate\(96 800\) scale\(1\)">(.*?)</g>', svg).group(1)
ONGGI = line_with('<g transform="translate(586 830) scale(1.25)">')
ONGGI = ONGGI[ONGGI.index('>') + 1:-len('</g>')]
LANTERN = re.search(r'<g transform="translate\(46.0 110.7\) scale\(1\)">(.*?)</g>', svg).group(1)
ROOF = line_with('<path class="roof2" d="M502 418') + line_with('<path class="eg" d="M502 418')


def myrtle(x, y, s=1.0):
    return f'<g transform="translate({num(x)} {num(y)}) scale({s})">{MYRTLE}</g>'


def onggi(x, y, s=1.0):
    return f'<g transform="translate({num(x)} {num(y)}) scale({s})">{ONGGI}</g>'


def lantern(x, y, s=1.0):
    return f'<g transform="translate({num(x)} {num(y)}) scale({s})">{LANTERN}</g>'


def lamp_post(x, y, flip=False):
    """The board's lane lamp: a post with an arm and a paper lantern hanging from it."""
    k = -1 if flip else 1
    return (f'<g><g transform="translate({x} {y}) scale({k} 1)"><ellipse class="sh" cx="2" cy="1" rx="12" ry="3"/>'
            '<rect class="lpost" x="-2.5" y="-78" width="5" height="78"/><rect class="lpost" x="-2.5" y="-78" width="22" height="4"/></g>'
            + lantern(x + 16 * k, y - 74, .8) + '</g>')


def roof(cx, ye, sx, sy=None):
    """Omokdae's hip-and-gable roof, its eaves' middle at (cx, ye)."""
    return f'<g transform="translate({num(cx)} {num(ye)}) scale({sx} {sy or sx}) translate(-560 -418)">{ROOF}</g>'


def hall(cx, yb, w, h, cols):
    """A hall on a stone base: cream walls between red columns, a red lintel, a tiled roof."""
    x0 = cx - w / 2
    out = [f'<rect class="st" x="{num(x0 - 6)}" y="{num(yb - 2)}" width="{num(w + 12)}" height="10"/>',
           f'<rect class="pav" x="{num(x0)}" y="{num(yb - h)}" width="{num(w)}" height="{num(h)}"/>']
    for i in range(cols):
        out.append(f'<rect class="col" x="{num(x0 + i * (w - 4) / (cols - 1))}" y="{num(yb - h)}" width="4" height="{num(h)}"/>')
    for i in range(cols - 1):
        a = x0 + i * (w - 4) / (cols - 1) + 4
        b = x0 + (i + 1) * (w - 4) / (cols - 1)
        out.append(f'<rect class="win" x="{num(a + 3)}" y="{num(yb - h + 8)}" width="{num(b - a - 6)}" height="{num(h * .4)}"/>')
    out.append(f'<rect class="dan" x="{num(x0)}" y="{num(yb - h)}" width="{num(w)}" height="5"/>')
    out.append(roof(cx, yb - h + 4, w / 68))
    return ''.join(out)


def gaeksa(cx, yb):
    """Jeonju Gaeksa: the Jupungwan hall raised above its lower east and west wings."""
    return '<g>' + hall(cx - 92, yb, 68, 26, 4) + hall(cx + 92, yb, 68, 26, 4) + hall(cx, yb, 92, 44, 5) + '</g>'


def jaman(houses):
    """Jaman Mural Village: small painted houses with flat roofs stepping up the hill."""
    out = ['<g>']
    for x, y, w, h, c in houses:
        out.append(f'<rect class="{c}" x="{x}" y="{y - h}" width="{w}" height="{h}"/><rect class="gi" x="{x - 2}" y="{y - h - 3}" width="{w + 4}" height="4"/>'
                   f'<rect class="win" x="{num(x + w * .22)}" y="{num(y - h * .66)}" width="{num(w * .22)}" height="{num(h * .3)}"/>'
                   f'<rect class="win" x="{num(x + w * .58)}" y="{num(y - h * .66)}" width="{num(w * .2)}" height="{num(h * .3)}"/>')
    return ''.join(out) + '</g>'


def hanbyeokdang(x, y):
    """Hanbyeokdang: a small open pavilion on a rock bluff above Jeonjucheon."""
    return (f'<g><path class="rk" d="M{x - 70} 580L{x - 56} {y + 30}Q{x - 40} {y + 4} {x - 10} {y + 2}H{x + 40}Q{x + 62} {y + 8} {x + 70} {y + 40}L{x + 84} 580Z"/>'
            f'<path class="rk2" d="M{x + 40} {y + 2}Q{x + 62} {y + 8} {x + 70} {y + 40}L{x + 84} 580H{x + 50}Q{x + 50} {y + 40} {x + 40} {y + 2}Z"/>'
            f'<path class="rk2" d="M{x - 46} 560L{x - 30} {y + 40}L{x - 26} {y + 40}L{x - 38} 560Z M{x + 4} 572L{x + 10} {y + 30}L{x + 14} {y + 30}L{x + 10} 572Z"/>'
            f'<rect class="st" x="{x - 30}" y="{y - 6}" width="60" height="8"/>'
            + ''.join(f'<rect class="col" x="{x - 26 + i * 16.7:.1f}" y="{y - 30}" width="3" height="24"/>' for i in range(4))
            + f'<rect class="wood" x="{x - 26}" y="{y - 16}" width="52" height="2.5"/>'
            + roof(x, y - 28, .62) + '</g>')


def stall(x, y, goods):
    """A Nambu Market night stall: a striped awning, a lantern under it, a counter of goods."""
    stripes = ''.join(f'<path class="{"dan" if i % 2 == 0 else "lan"}" d="M{num(-40 + i * 10)} -62H{num(-30 + i * 10)}L{num(-32.5 + i * 11.25)} -48H{num(-44 + i * 11.25)}Z"/>' for i in range(8))
    return (f'<g transform="translate({x} {y})"><ellipse class="sh" cx="2" cy="1" rx="48" ry="6"/>'
            '<rect class="lpost" x="-38" y="-62" width="4" height="62"/><rect class="lpost" x="34" y="-62" width="4" height="62"/>'
            + stripes + '<rect class="lpost" x="-42" y="-66" width="84" height="4"/>'
            + lantern(0, -48, .55) + '<rect class="plat" x="-36" y="-22" width="72" height="22"/><rect class="curb" x="-36" y="-22" width="72" height="4"/>'
            + goods + '</g>')


def bowl(x, y, cls='pr1'):
    return f'<path class="{cls}" d="M{num(x - 6)} {num(y - 5)}H{num(x + 6)}Q{num(x + 6)} {num(y)} {num(x)} {num(y)}Q{num(x - 6)} {num(y)} {num(x - 6)} {num(y - 5)}Z"/>'


def market(x, y):
    goods = [''.join(bowl(gx, -22) for gx in (-20, -6, 8, 22)),
             '<g transform="translate(-14 -22) scale(.45)">' + ONGGI_JAR + '</g><g transform="translate(10 -22) scale(.55)">' + ONGGI_JAR + '</g>',
             ''.join(f'<rect class="{c}" x="{gx}" y="-30" width="10" height="8" rx="2"/>' for gx, c in ((-28, 'pr3'), (-14, 'pr1'), (0, 'pr2'), (14, 'pr3')))]
    out = ['<g>', f'<path class="string" d="M{x - 130} {y - 70}Q{x} {y - 50} {x + 130} {y - 70}" fill="none" stroke-width="1.2"/>']
    out += [stall(x - 92, y, goods[0]), stall(x, y + 6, goods[1]), stall(x + 92, y, goods[2])]
    return ''.join(out) + '</g>'


ONGGI_JAR = re.search(r'<path class="jar" d="[^"]*"/><path class="jarl" d="[^"]*"/><ellipse class="jars"[^>]*/><rect class="jars"[^>]*/>', svg).group(0)


def parasol(cls, rot):
    return (f'<g transform="rotate({rot})"><rect class="lpost" x="-1.5" y="-62" width="3" height="62"/>'
            f'<path class="{cls}" d="M-30 -48Q-28 -74 0 -78Q28 -74 30 -48Q22 -53 15 -48Q7 -53 0 -48Q-7 -53 -15 -48Q-22 -53 -30 -48Z"/>'
            '<path class="eg" d="M0 -78L-15 -48M0 -78L0 -48M0 -78L15 -48" stroke-width="1" fill="none"/>'
            '<rect class="lpost" x="-1.5" y="-84" width="3" height="7"/></g>')


def parasols(x, y, s=1.0):
    """Oiled-paper parasols, a Jeonju craft, standing open outside a workshop."""
    return (f'<g transform="translate({x} {y}) scale({s})"><ellipse class="sh" cx="2" cy="1" rx="44" ry="6"/>'
            + parasol('pr2', -22) + parasol('pr3', 20) + parasol('pr1', 0) + '</g>')


def pyeongsang(x, y):
    """A raised wooden platform with a low table and two brass bowls of bibimbap."""
    return (f'<g transform="translate({x} {y}) scale(1.3)"><ellipse class="sh" cx="2" cy="2" rx="60" ry="7"/>'
            '<g class="lpost"><rect x="-50" y="-14" width="5" height="14"/><rect x="45" y="-14" width="5" height="14"/><rect x="-2" y="-14" width="5" height="14"/></g>'
            '<path class="plat" d="M-56 -14H56L50 -24H-50Z"/><rect class="lpost" x="-56" y="-14" width="112" height="3"/>'
            '<g class="lpost"><rect x="-18" y="-34" width="4" height="12"/><rect x="14" y="-34" width="4" height="12"/></g>'
            '<rect class="lpost" x="-24" y="-38" width="48" height="5" rx="2"/>' + bowl(-9, -38) + bowl(9, -38) + '</g>')


def bridge(cx, y):
    """Namcheongyo: a stone arch bridge over Jeonjucheon with the long Cheongyeonru pavilion on top."""
    out = [f'<g transform="translate({cx} {y})"><ellipse class="wa2" cx="0" cy="40" rx="96" ry="5"/>',
           '<rect class="st" x="-90" y="0" width="180" height="40"/>']
    for ax in (-56, 0, 56):
        out.append(f'<path class="ar" d="M{ax - 18} 40V26A18 16 0 0 1 {ax + 18} 26V40Z"/>')
    out.append('<g class="wj" stroke-width="1" fill="none"><path d="M-90 10H90M-90 20H-76M76 20H90"/></g>')
    out.append('<rect class="curb" x="-94" y="-4" width="188" height="6"/>')
    out += [f'<rect class="col" x="{num(-80 + i * 22.4)}" y="-40" width="4" height="36"/>' for i in range(8)]
    out.append('<rect class="wood" x="-82" y="-14" width="164" height="2.5"/><rect class="dan" x="-84" y="-42" width="168" height="5"/>')
    out.append(roof(0, -38, 2.15, 1.25) + '</g>')
    return ''.join(out)


def stream():
    """Jeonjucheon coming out from behind the houses and running off east."""
    return ('<path class="wa" d="M780 708C860 730 940 752 1020 762S1180 780 1240 786V872C1160 860 1080 848 1000 834S840 762 744 708Z"/>'
            '<g class="wa2"><rect x="900" y="770" width="40" height="3" rx="1.5" transform="rotate(16 900 770)"/>'
            '<rect x="1110" y="810" width="56" height="3" rx="1.5" transform="rotate(6 1110 810)"/>'
            '<rect x="820" y="738" width="26" height="2.5" rx="1.25" transform="rotate(24 820 738)"/>'
            '<rect x="1160" y="836" width="40" height="2.5" rx="1.25" transform="rotate(4 1160 836)"/></g>')


def dam(x, y, w):
    """A stretch of the village's tiled earthen wall."""
    return (f'<g><ellipse class="sh" cx="{x + w / 2}" cy="{y + 1}" rx="{w / 2 + 8}" ry="4"/><rect class="dam" x="{x}" y="{y - 26}" width="{w}" height="26"/>'
            f'<path class="damj" stroke-width="1.1" d="M{x} {y - 13}H{x + w}" fill="none"/>'
            f'<path class="gi" d="M{x - 6} {y - 24}L{x - 2} {y - 32}H{x + w + 2}L{x + w + 6} {y - 24}Z"/></g>')


# Canvas
svg = svg.replace('width="680" height="1400" viewBox="0 0 680 1400"', f'width="{WW}" height="1400" viewBox="{L} 0 {WW} 1400"', 1)
svg = svg.replace('<rect x="0" y="0" width="680" height="1400" rx="16"/>', f'<rect x="{L}" y="0" width="{WW}" height="1400" rx="16"/>', 1)
for c, y, h in (('s1', 0, 260), ('s2', 250, 170), ('s3', 410, 200)):
    svg = svg.replace(f'<rect class="{c}" x="0" y="{y}" width="680" height="{h}"/>', f'<rect class="{c}" x="{L}" y="{y}" width="{WW}" height="{h}"/>', 1)
svg = svg.replace('<title>Kkul on the Jeonju trail</title>', '<title>Jeonju trail, wide</title>', 1)

# Style: the new classes, light then dark, and the dark ones again for prefers-color-scheme.
light = ''.join('.' + k + '{fill:' + l + '}' for k, (l, d) in NEW.items())
dark = ''.join('[data-mode="dark"] .' + k + '{fill:' + d + '}' for k, (l, d) in NEW.items())
media = '@media (prefers-color-scheme:dark){' + ''.join(':root:not([data-mode]) .' + k + '{fill:' + d + '}' for k, (l, d) in NEW.items()) + '}'
svg = svg.replace('</style>', light + dark + media + '</style>', 1)

# Sky: more stars and clouds.
STAR = 'M0 -5L1.2 -1.2L5 0L1.2 1.2L0 5L-1.2 1.2L-5 0L-1.2 -1.2Z'
sky = [f'<path class="star" transform="translate({x} {y}) scale({s})" d="{STAR}"/>' for x, y, s in (
    (-500, 40, .8), (-430, 180, .6), (-330, 70, 1), (-210, 30, .6), (-120, 200, .7), (-60, 130, .5),
    (730, 40, .7), (810, 210, .6), (900, 90, 1), (1010, 30, .6), (1080, 180, .8), (1170, 110, .6))]
sky += [f'<rect class="cl" x="{x}" y="{y}" width="{w}" height="{h}" rx="{num(h / 2)}"/>' for x, y, w, h in (
    (-470, 300, 170, 12), (-420, 318, 100, 9), (-210, 236, 130, 11), (760, 300, 160, 12), (800, 318, 96, 9), (1040, 250, 150, 12))]
anchor = '<rect class="cl" x="540" y="254" width="100" height="9" rx="4.5"/>'
svg = svg.replace(anchor, anchor + '\n' + ''.join(sky), 1)

# The far ridge carries on both ways.
svg = svg.replace('<path class="far" d="M0 486L70 462',
                  f'<path class="far" d="M{L} 470L-470 482L-400 458L-330 474L-250 450L-170 470L-90 456L0 486L70 462', 1)
svg = svg.replace('L620 468L680 458V600H0Z"/>', f'L620 468L680 458L760 474L840 448L920 462L1000 444L1080 466L1160 450L{R} 462V600H{L}Z"/>', 1)

# West: Jeonju Gaeksa's halls past Pungnammun.
svg = svg.replace('<path class="st" d="M66 548L72 482H208L214 548Z"/>', gaeksa(-300, 548) + '\n<path class="st" d="M66 548L72 482H208L214 548Z"/>', 1)

# East: Omokdae's hill runs on to Jaman Mural Village and Hanbyeokdang's bluff.
old_hill = '<path class="hill" d="M430 566Q470 474 540 456Q610 442 690 486V580H430Z"/>'
new_hill = ('<path class="hill" d="M430 566Q470 474 540 456Q610 442 690 486Q730 506 770 500Q860 450 960 446Q1020 444 1050 470'
            f'Q1080 500 1120 492Q1180 470 {R} 460V580H430Z"/>'
            '<path class="hill2" d="M900 452Q940 446 960 446Q1020 444 1050 470Q1070 488 1080 500V580H980Q960 520 900 452Z"/>')
svg = svg.replace(old_hill, new_hill, 1)
svg = svg.replace('<path class="hill2" d="M600 446Q650 452 690 486V580H560Q600 520 600 446Z"/>',
                  '<path class="hill2" d="M600 446Q650 452 690 486Q720 504 752 502Q708 530 700 580H560Q600 520 600 446Z"/>', 1)
houses = [(770, 548, 30, 22, 'jm1'), (804, 540, 26, 20, 'jm2'), (834, 534, 30, 24, 'jm3'), (868, 524, 26, 20, 'jm1'),
          (896, 516, 30, 22, 'jm2'), (930, 508, 24, 18, 'jm3'), (790, 566, 32, 22, 'jm3'), (828, 560, 28, 22, 'jm1'),
          (862, 552, 32, 24, 'jm2'), (900, 544, 28, 22, 'jm1'), (934, 536, 30, 22, 'jm2'), (968, 530, 26, 20, 'jm3'),
          (956, 494, 24, 18, 'jm1'), (998, 524, 26, 20, 'jm1')]
east = jaman(houses) + hanbyeokdang(1150, 492) + myrtle(1060, 520, .5) + myrtle(1200, 500, .45)
svg = svg.replace('<rect class="st" x="522" y="440" width="76" height="9"/>', east + '\n<rect class="st" x="522" y="440" width="76" height="9"/>', 1)

# The village: every row of roofs carries on to both edges.
svg = svg.replace('<path class="vb" d="M0 556Q120 540 240 552T480 548T680 552V720H0Z"/>',
                  f'<path class="vb" d="M{L} 552Q-270 540 0 556Q120 540 240 552T480 548T680 552Q950 540 {R} 556V720H{L}Z"/>', 1)
start = svg.index('\n', svg.index('<path class="vb"')) + 1
end = svg.index('<path class="lane"')
block = svg[start:end].rstrip('\n').split('\n')


def cls(line):
    return re.match(r'<\w+ class="(\w+)"', line).group(1)


houses_out = []
for ln in block:
    c = cls(ln)
    h = houses_out[-1] if houses_out else None
    if c == 'wallw' or h is None or (c == 'gi' and 'rib' in h['cls'] and 'wallw' not in h['cls'] and h['cls'][-1] == 'gi'):
        houses_out.append({'lines': [], 'cls': []})
        h = houses_out[-1]
    h['lines'].append(ln)
    h['cls'].append(c)


def xs(d):
    out, cmd, args = [], None, []
    for t in re.findall(r'[MQHLZTVC]|-?\d+(?:\.\d+)?', d):
        if t.isalpha():
            cmd, args = t, []
            continue
        args.append(float(t))
        need = {'M': 2, 'L': 2, 'T': 2, 'Q': 4, 'C': 6, 'H': 1, 'V': 1}[cmd]
        if len(args) == need:
            out += [args[i] for i in range(0, need, 2)] if cmd != 'V' else []
            args = []
    return out


rows = {}
for h in houses_out:
    roof_line = h['lines'][h['cls'].index('gi')]
    v = xs(re.search(r' d="([^"]+)"', roof_line).group(1))
    h['x0'], h['x1'] = min(v), max(v)
    rib = h['lines'][h['cls'].index('rib')]
    key = re.search(r'stroke-width="([^"]+)"', rib).group(1)
    rows.setdefault(key, []).append(h)

new_block = []
for key, hs in rows.items():
    lo, hi = min(h['x0'] for h in hs), max(h['x1'] for h in hs)
    span = hi - lo + 6
    copies = []
    for k in (-2, -1, 1, 2):
        for h in hs:
            a, b = h['x0'] + k * span, h['x1'] + k * span
            if b > L - 20 and a < R + 20:
                copies.append(f'<g transform="translate({num(k * span)} 0)">' + ''.join(h['lines']) + '</g>')
    new_block += copies
    for h in hs:
        new_block += h['lines']
svg = svg[:start] + '\n'.join(new_block) + '\n' + svg[end:]

# The ground across the whole width.
svg = svg.replace('<path class="g1" d="M0 708Q170 704 294 708H386Q520 708 680 706V1400H0Z"/>',
                  f'<path class="g1" d="M{L} 708Q-270 712 0 708Q170 704 294 708H386Q520 708 680 706Q950 704 {R} 708V1400H{L}Z"/>', 1)

# Props on the ground, each wrapped whole so the ground strip keeps or drops it in one piece.
props = []
for cx, cy, rx, ry in ((-420, 960, 160, 54), (-140, 1150, 170, 58), (-430, 1300, 150, 46), (960, 1010, 160, 54), (1100, 1220, 150, 52), (840, 1320, 150, 46)):
    props.append(f'<g><ellipse class="g2" cx="{cx}" cy="{cy}" rx="{rx}" ry="{ry}"/><ellipse class="g3" cx="{cx - 20}" cy="{cy + 22}" rx="{int(rx * .6)}" ry="{int(ry * .6)}"/></g>')
# West: the night market by Pungnammun, parasols, a bibimbap platform, myrtles, onggi, lamps.
props.append(market(-330, 800))
props += [parasols(-110, 960), pyeongsang(-400, 1080), myrtle(-500, 900, .9), myrtle(-200, 1170), myrtle(-480, 1360, .8),
          onggi(-260, 1300, 1.1), lamp_post(-60, 1240), lamp_post(-470, 1210, flip=True)]
# East: Jeonjucheon and the Namcheongyo bridge, then parasols, a platform, myrtles, onggi, lamps.
props.append('<g>' + stream() + bridge(1030, 790) + '</g>')
props += [myrtle(780, 860, .85), parasols(1140, 980, .9), pyeongsang(900, 1130), onggi(1120, 1300, 1.1), myrtle(1180, 1140, .9),
          lamp_post(770, 1060, flip=True), lamp_post(1030, 1360), myrtle(780, 1390, .7)]
# Fallen crape myrtle petals.
for i, (x, y) in enumerate(((-300, 900), (-420, 1180), (-80, 1080), (-320, 1250), (880, 960), (1040, 1100), (920, 1240), (1180, 1060))):
    props.append(f'<ellipse class="cm{i % 2 + 1}" cx="{x}" cy="{y}" rx="4.5" ry="3" transform="rotate({(i * 37) % 120 - 60} {x} {y})"/>')
svg = svg.replace('<path class="string" d="M-10 96Q340 196 690 86"', '\n'.join(props) + '\n<path class="string" d="M-10 96Q340 196 690 86"', 1)

# The lantern string runs on to both edges.


def quad(p0, p1, p2, t):
    return tuple((1 - t) ** 2 * a + 2 * (1 - t) * t * b + t * t * c for a, b, c in zip(p0, p1, p2))


strings = []
for p0, p1, p2, ts in (((L - 20, 40), (-280, 160), (-10, 96), (.14, .38, .62, .86)), ((690, 86), (960, 170), (R + 20, 40), (.14, .38, .62, .86))):
    strings.append(f'<path class="string" d="M{p0[0]} {p0[1]}Q{p1[0]} {p1[1]} {p2[0]} {p2[1]}" fill="none" stroke-width="1.6"/>')
    strings += [lantern(*quad(p0, p1, p2, t)) for t in ts]
svg = svg.replace('\n<ellipse class="sh" cx="345" cy="787"', '\n' + '\n'.join(strings) + '\n<ellipse class="sh" cx="345" cy="787"', 1)

open(OUT, 'w').write(svg)
print('wrote', os.path.normpath(OUT))
