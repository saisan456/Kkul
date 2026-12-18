#!/usr/bin/env python3
"""Usage: tools/trail/busan-wide.py, then tools/trail/make-art.py busan.

Widens the approved Busan board to 1760 wide. The board keeps its coordinates (viewBox starts at -540). The left
side carries Gamcheon's terraced houses over a second hill (the board's own village, mirrored) and on to Busan
port, with red and white container cranes and a container ship at the quay; the right side lands Gwangan Bridge
on Dalmaji hill past Haeundae's last towers, with the Blueline Park sky capsules running along the coast, and
Haedong Yonggungsa on its rocks above the sea at the far end. The beach runs the whole width."""
import os
import re

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..', 'Inspiration', 'grammar-trail')
SRC = os.path.join(ROOT, '09-busan-trail.svg')
OUT = os.path.join(ROOT, '09-busan-trail-wide.svg')
L, R = -540, 1220
WW = R - L

NEW = {'tr': ('#5A5262', '#191A30'), 'tc': ('#C8503C', '#7A3428'), 'tw': ('#F6E7CE', '#4A4462'),
       'tube': ('#F07A62', '#A84A3A'), 'wood': ('#C8975A', '#4E3C34'), 'wood2': ('#A87A48', '#3A2C28')}


def num(v):
    return ('%.1f' % v).rstrip('0').rstrip('.')


svg = open(SRC).read()


def line_with(prefix):
    i = svg.index(prefix)
    return svg[i:svg.index('\n', i)]


CLOUD = re.search(r'<g transform="translate\(80 170\) scale\(1.1\)">(.*?)</g>', svg).group(1)
GULL_D = 'M-14 2Q-7 -8 0 0Q7 -8 14 2'
BOAT = re.search(r'<g transform="translate\(420 640\)">(.*?)</g>', svg).group(1)
STARFISH = re.search(r'<g transform="translate\(176 1078\) rotate\(10\) scale\(1.6\)">(.*?)</g>', svg).group(1)
SHELL = re.search(r'<g transform="translate\(150 1370\) rotate\(-10\) scale\(1\)">(.*?)</g>', svg).group(1)
SEAGULL = re.search(r'<g transform="translate\(150 1000\)">(.*?)</g>', svg).group(1)
CASTLE = re.search(r'<g transform="translate\(590 1308\)">(.*?)</g>', svg).group(1)
TETRA = [line_with('<g transform="translate(520 662) rotate(8) scale(1.55)">'), line_with('<g transform="translate(506 680) rotate(-5) scale(1.65)">')]

uid = [0]


def cloud(x, y, s):
    return f'<g transform="translate({x} {y}) scale({s})">{CLOUD}</g>'


def gull(x, y, s):
    return f'<path class="gull" transform="translate({x} {y}) scale({s})" d="{GULL_D}" fill="none" stroke-width="2.6" stroke-linecap="round"/>'


def boat(x, y, s=1.0):
    return f'<g transform="translate({x} {y}) scale({s})">{BOAT}</g>'


def umbrella(x, y, cls, tilt, towel=True, s=1.0):
    uid[0] += 1
    cid = f'pw{uid[0]}'
    canopy = 'M-48 -74C-44 -104 -20 -112 0 -112C20 -112 44 -104 48 -74Q36 -66 24 -74Q12 -66 0 -74Q-12 -66 -24 -74Q-36 -66 -48 -74Z'
    t = ('<path class="towel" d="M-40 -2L-30 -16H22L14 -2Z"/><path class="pw" d="M-32 -2L-23 -16H-16L-25 -2ZM-10 -2L-1 -16H6L-3 -2Z"/>') if towel else ''
    return (f'<g transform="translate({x} {y}) scale({s})"><ellipse class="sh" cx="10" cy="2" rx="50" ry="9"/>{t}'
            f'<g transform="rotate({tilt} 0 0)"><rect class="pole" x="-2" y="-96" width="4" height="96"/><clipPath id="{cid}"><path d="{canopy}"/></clipPath>'
            f'<path class="{cls}" d="{canopy}"/><path class="pw" d="M0 -100L-24 -60H-12ZM0 -100L12 -60H24Z" clip-path="url(#{cid})"/><circle class="pole" cx="0" cy="-99" r="3"/></g></g>')


def starfish(x, y, rot, s):
    return f'<g transform="translate({x} {y}) rotate({rot}) scale({s})">{STARFISH}</g>'


def shell(x, y, rot, s):
    return f'<g transform="translate({x} {y}) rotate({rot}) scale({s})">{SHELL}</g>'


def seagull(x, y, flip=False):
    return f'<g transform="translate({x} {y}) scale({-1 if flip else 1} 1)">{SEAGULL}</g>'


def castle(x, y, s=1.0):
    return f'<g transform="translate({x} {y}) scale({s})">{CASTLE}</g>'


def tube(x, y):
    """A striped swim ring lying on the sand."""
    return (f'<g transform="translate({x} {y})"><ellipse class="sh" cx="4" cy="3" rx="34" ry="9"/>'
            '<path class="tube" d="M-30 -8A30 13 0 1 0 30 -8A30 13 0 1 0 -30 -8ZM-14 -8A14 5 0 1 1 14 -8A14 5 0 1 1 -14 -8Z" fill-rule="evenodd"/>'
            '<path class="pw" d="M-30 -8Q-28 -2 -20 2L-16 -4Q-14 -6 -14 -8Z M20 2Q28 -2 30 -8H14Q14 -6 16 -4Z M-6 -20Q0 -21 6 -20L5 -13Q0 -13 -5 -13Z"/></g>')


def lifeguard(x, y):
    """A Haeundae lifeguard chair: a tall wooden frame with a ladder and a red-and-white parasol."""
    uid[0] += 1
    cid = f'pw{uid[0]}'
    canopy = 'M-34 -150C-30 -170 -14 -176 0 -176C14 -176 30 -170 34 -150Q24 -145 17 -150Q8 -145 0 -150Q-8 -145 -17 -150Q-24 -145 -34 -150Z'
    return (f'<g transform="translate({x} {y})"><ellipse class="sh" cx="6" cy="2" rx="40" ry="7"/>'
            '<path class="wood2" d="M-28 0L-18 -86H-12L-22 0Z M28 0L18 -86H12L22 0Z"/>'
            '<g class="wood"><rect x="-24" y="-30" width="48" height="4"/><rect x="-21" y="-58" width="42" height="4"/></g>'
            '<rect class="wood" x="-22" y="-92" width="44" height="8"/><rect class="wood2" x="-22" y="-120" width="4" height="30"/><rect class="wood2" x="-22" y="-120" width="40" height="4"/>'
            '<rect class="pole" x="-1.5" y="-174" width="3" height="84"/>'
            f'<clipPath id="{cid}"><path d="{canopy}"/></clipPath><path class="p2" d="{canopy}"/>'
            f'<path class="pw" d="M0 -166L-17 -140H-8ZM0 -166L8 -140H17Z" clip-path="url(#{cid})"/></g>')


def crane(x, y):
    """A ship-to-shore container crane seen side on: two legs, a girder, a boom out over the water."""
    return (f'<g transform="translate({x} {y})">'
            '<path class="r2" d="M-22 0L-18 -86H-12L-14 0Z M22 0L18 -86H12L14 0Z"/>'
            '<path class="rail" d="M-17 -40H17V-34H-17Z M-16 -64H16V-60H-16Z"/>'
            '<rect class="r2" x="-74" y="-94" width="112" height="8"/><rect class="rail" x="-74" y="-94" width="112" height="2.5"/>'
            '<path class="rail" d="M-6 -94V-124H2V-94Z"/><path class="r2" d="M-2 -122L-70 -94H-62L-2 -114Z M-2 -122L34 -94H28L-2 -114Z" />'
            '<rect class="rail" x="-36" y="-86" width="10" height="7"/><path class="twl" d="M-31 -79V-50" stroke-width="1"/></g>')


def containers(x0, x1, y, rows):
    cls = ('h1', 'r1', 'h2', 'h3', 'h4', 'r2', 'h6')
    out, k = [], 0
    for r in range(rows):
        x = x0 + (r % 2) * 6
        while x + 22 <= x1:
            out.append(f'<rect class="{cls[k % len(cls)]}" x="{x}" y="{y - (r + 1) * 9}" width="22" height="9"/><path class="cbs" d="M{x + 7} {y - (r + 1) * 9}v9h1v-9ZM{x + 14} {y - (r + 1) * 9}v9h1v-9Z"/>')
            x, k = x + 23, k + 3
    return ''.join(out)


def ship(x, y):
    """A container ship at the quay, stacked high, its bridge house at the stern."""
    return (f'<g><path class="r1" d="M{x} {y}H{x + 190}L{x + 176} {y + 24}H{x + 10}Z"/><path class="r2" d="M{x + 6} {y + 16}H{x + 182}L{x + 176} {y + 24}H{x + 10}Z"/>'
            + containers(x + 40, x + 186, y, 3)
            + f'<rect class="rail" x="{x + 8}" y="{y - 40}" width="26" height="40"/><g class="dwin"><rect x="{x + 11}" y="{y - 34}" width="20" height="4"/><rect x="{x + 11}" y="{y - 24}" width="20" height="4"/></g>'
            f'<rect class="r1" x="{x + 18}" y="{y - 52}" width="6" height="12"/></g>')


def port():
    out = ['<g>', f'<rect class="bw" x="{L - 20}" y="596" width="232" height="14"/><rect class="rocks" x="{L - 20}" y="608" width="232" height="5"/>',
           containers(L - 10, -380, 596, 3), crane(-500, 596), crane(-420, 596), ship(-560, 628), '</g>']
    return ''.join(out)


def towers():
    out = []
    for x, top, w in ((690, 430, 22), (714, 404, 26), (744, 446, 20)):
        out.append(f'<rect class="tw1" x="{x}" y="{top}" width="{w}" height="{486 - top}"/><rect class="tw2" x="{x + w * .62:.1f}" y="{top}" width="{w * .38:.1f}" height="{486 - top}"/>')
        out.append('<path class="twin" d="' + ''.join(f'M{x + 3} {yy}h{w * .55:.1f}v2.2h-{w * .55:.1f}Z' for yy in range(top + 10, 480, 9)) + '"/>')
    return ''.join(out)


def dalmaji():
    """Dalmaji hill, where the bridge comes ashore, with the Blueline sky capsules on their rail along the coast."""
    hill = 'M736 612Q770 560 800 528Q850 478 920 470Q990 466 1030 520Q1060 560 1080 612Z'
    out = [f'<path class="mtl" d="{hill}"/>',
           '<path class="trees" d="M792 540A12 12 0 0 1 812 520A14 14 0 0 1 838 498A16 16 0 0 1 870 482A16 16 0 0 1 904 474A16 16 0 0 1 936 474A16 16 0 0 1 968 480A14 14 0 0 1 994 494A12 12 0 0 1 1012 512Q960 520 900 522Q840 526 792 540Z"/>',
           '<path class="tree" d="M820 534A10 10 0 0 1 838 518A12 12 0 0 1 862 504A12 12 0 0 1 888 498A12 12 0 0 1 914 500A12 12 0 0 1 938 512Q880 518 820 534Z"/>']
    for x, y, w, h, c in ((800, 600, 26, 20, 'h5'), (830, 604, 22, 16, 'h1'), (860, 598, 30, 22, 'h3'), (896, 604, 22, 16, 'h2'), (924, 600, 28, 20, 'h6'), (958, 604, 24, 16, 'h4'), (990, 600, 28, 20, 'h5'), (1024, 604, 24, 16, 'h1')):
        out.append(f'<rect class="{c}" x="{x}" y="{y - h}" width="{w}" height="{h}"/><rect class="r2" x="{x - 1}" y="{y - h - 3}" width="{w + 2}" height="3"/>'
                   f'<rect class="win" x="{x + 4}" y="{y - h + 5}" width="5" height="5"/><rect class="win" x="{x + w - 9}" y="{y - h + 5}" width="5" height="5"/>')
    # The sky capsule rail rises along the slope above the houses.
    rail = [(760, 586), (820, 566), (880, 558), (940, 560), (1000, 570), (1060, 590)]
    for x, y in rail:
        out.append(f'<rect class="rails" x="{x - 2}" y="{y}" width="4" height="{612 - y}"/>')
    d = 'M' + 'L'.join(f'{x} {y}' for x, y in rail)
    out.append(f'<path class="brs" d="{d}" fill="none" stroke-width="4"/>')
    for (x, y), c in zip(((790, 571), (850, 557), (912, 554), (972, 560), (1030, 575)), ('p2', 'p1', 'p3', 'h4', 'p1')):
        out.append(f'<rect class="{c}" x="{x - 12}" y="{y - 22}" width="24" height="20" rx="5"/><rect class="pw" x="{x - 8}" y="{y - 18}" width="16" height="8" rx="2.5"/><rect class="rails" x="{x - 1}" y="{y - 3}" width="2" height="5"/>')
    return '<g>' + ''.join(out) + '</g>'


def hall(cx, yb, w, h):
    """A temple hall: red posts, cream walls, a dark tiled roof with lifted eaves."""
    x0 = cx - w / 2
    return (f'<rect class="tw" x="{num(x0)}" y="{num(yb - h)}" width="{w}" height="{h}"/>'
            + ''.join(f'<rect class="tc" x="{num(x0 + k * (w - 3) / 3)}" y="{num(yb - h)}" width="3" height="{h}"/>' for k in range(4))
            + f'<rect class="win" x="{num(x0 + w * .3)}" y="{num(yb - h * .7)}" width="{num(w * .4)}" height="{num(h * .45)}"/>'
            + f'<path class="tr" d="M{num(x0 - w * .3)} {num(yb - h + 2)}Q{num(x0 - w * .1)} {num(yb - h + 6)} {num(x0 + w * .1)} {num(yb - h + 4)}H{num(x0 + w * .9)}'
              f'Q{num(x0 + w * 1.1)} {num(yb - h + 6)} {num(x0 + w * 1.3)} {num(yb - h + 2)}L{num(x0 + w * .95)} {num(yb - h - w * .28)}H{num(x0 + w * .05)}Z"/>')


def yonggungsa():
    """Haedong Yonggungsa: a temple on the rocks right above the sea, its halls stepping up, a stone pagoda in front."""
    out = ['<g>', '<path class="rock" d="M1060 660Q1066 620 1100 604Q1130 584 1170 588Q1200 584 1240 594V664Z"/>',
           '<path class="rocks" d="M1170 588Q1200 584 1240 594V664H1180Q1196 630 1170 588Z M1060 660Q1066 620 1100 604Q1086 630 1090 660Z"/>',
           '<path class="rocks" d="M1110 640L1124 612L1128 612L1118 640Z M1200 646L1206 616L1210 616L1206 646Z"/>',
           '<rect class="bw" x="1098" y="600" width="104" height="6"/>',
           hall(1170, 572, 44, 22), hall(1126, 600, 36, 20), hall(1192, 600, 30, 18),
           '<rect class="tp" x="1100" y="588" width="10" height="12"/><rect class="tp" x="1097" y="584" width="16" height="3"/><rect class="tp" x="1101" y="575" width="8" height="9"/>'
           '<rect class="tp" x="1098" y="572" width="14" height="3"/><rect class="tp" x="1102" y="564" width="6" height="8"/><rect class="tp" x="1099" y="561" width="12" height="3"/><rect class="tps" x="1104" y="552" width="2" height="9"/>',
           '<rect class="foam" x="1062" y="660" width="170" height="3" rx="1.5" opacity=".8"/>', '</g>']
    return ''.join(out)


def scallop_foam(x0, n, y0, y1):
    """The board's wave edge, n scallops from x0; its underside runs from y0 at x0 to y1 at the far end."""
    d, x = f'M{x0} 714', x0
    for k in range(n):
        d += f'Q{x + 14} {704 if k % 2 == 0 else 702} {x + 28} 708'
        x += 28
    return f'<path class="foam" d="{d}V{y1}Q{(x0 + x) / 2} 713 {x0} {y0}Z"/>'


# Canvas
svg = svg.replace('width="680" height="1400" viewBox="0 0 680 1400"', f'width="{WW}" height="1400" viewBox="{L} 0 {WW} 1400"', 1)
svg = svg.replace('<rect x="0" y="0" width="680" height="1400" rx="16"/>', f'<rect x="{L}" y="0" width="{WW}" height="1400" rx="16"/>', 1)
for c, y, h in (('s1', 0, 252), ('s2', 242, 130)):
    svg = svg.replace(f'<rect class="{c}" x="0" y="{y}" width="680" height="{h}"/>', f'<rect class="{c}" x="{L}" y="{y}" width="{WW}" height="{h}"/>', 1)
svg = re.sub(r'<rect class="s3" x="0" y="(\d+)" width="680"', lambda m: f'<rect class="s3" x="{L}" y="{m.group(1)}" width="{WW}"', svg, count=1)
svg = svg.replace('<title>Kkul on the Busan trail</title>', '<title>Busan trail, wide</title>', 1)

light = ''.join('.' + k + '{fill:' + l + '}' for k, (l, d) in NEW.items())
dark = ''.join('[data-mode="dark"] .' + k + '{fill:' + d + '}' for k, (l, d) in NEW.items())
media = '@media (prefers-color-scheme:dark){' + ''.join(':root:not([data-mode]) .' + k + '{fill:' + d + '}' for k, (l, d) in NEW.items()) + '}'
svg = svg.replace('</style>', light + dark + media + '</style>', 1)

# Sky: clouds, gulls, night stars.
STAR = 'M0 -5L1.2 -1.2L5 0L1.2 1.2L0 5L-1.2 1.2L-5 0L-1.2 -1.2Z'
sky = [f'<path class="star" transform="translate({x} {y}) scale({s})" d="{STAR}"/>' for x, y, s in (
    (-480, 60, .8), (-360, 150, .6), (-210, 40, 1), (-80, 210, .6), (760, 60, .8), (900, 170, .6), (1020, 40, 1), (1160, 120, .7))]
sky += [cloud(-440, 150, 1), cloud(-160, 300, .7), cloud(-330, 380, .5), cloud(820, 130, .9), cloud(1060, 260, .75), cloud(900, 380, .5)]
sky += [gull(-260, 210, .9), gull(-232, 226, .6), gull(940, 250, .8), gull(966, 236, .55)]
svg = svg.replace('<path class="mt2" d=', ''.join(sky) + '\n<path class="mt2" d=', 1)

# Far ranges both ways.
svg = svg.replace('<path class="mt2" d="M0 492V420Q60 396 120 408', f'<path class="mt2" d="M{L} 492V418Q-470 400 -400 414Q-330 392 -260 410Q-190 396 -120 414Q-60 404 0 420Q60 396 120 408', 1)
svg = svg.replace('Q610 396 680 418V492Z"/>', f'Q610 396 680 418Q760 400 840 416Q920 398 1000 418Q1080 402 1160 420Q1190 414 {R} 418V492Z"/>', 1)
svg = svg.replace('Q610 422 680 440V492Z"/>', f'Q610 422 680 440Q780 428 880 444Q980 430 1080 446Q1150 436 {R} 444V492Z"/>', 1)

# Haeundae's last towers.
svg = svg.replace('<rect class="twc" x="593" y="196" width="4" height="20"/>', '<rect class="twc" x="593" y="196" width="4" height="20"/>' + towers(), 1)

# The sea across the whole width.
svg = svg.replace('<rect class="sea1" x="0" y="484" width="680" height="240"/><rect class="sea2" x="0" y="600" width="680" height="124"/>',
                  f'<rect class="sea1" x="{L}" y="484" width="{WW}" height="240"/><rect class="sea2" x="{L}" y="600" width="{WW}" height="124"/>', 1)
spk = ''.join(f'<rect class="spk" x="{x}" y="{y}" width="{w}" height="3" rx="1.5"/>' for x, y, w in (
    (-300, 640, 40), (-160, 670, 30), (-420, 690, 46), (-80, 700, 26), (780, 640, 40), (860, 690, 30), (980, 676, 46), (1100, 700, 34), (920, 630, 24)))
svg = svg.replace('<rect class="spk" x="600" y="690" width="40" height="3" rx="1.5"/>', '<rect class="spk" x="600" y="690" width="40" height="3" rx="1.5"/>' + spk, 1)

# Gwangan Bridge runs on east and comes ashore at Dalmaji hill.
ext = [f'<rect class="br2" x="{x}" y="556" width="4" height="44"/><rect class="br2" x="{x - 3}" y="598" width="10" height="5"/>' for x in (718, 758)]
ext.append('<rect class="br1" x="700" y="538" width="130" height="6"/><rect class="br2" x="700" y="544" width="130" height="10"/><rect class="br1" x="700" y="554" width="130" height="4"/>')
ext.append('<path class="brz" d="' + ''.join(f'M{x} 554L{x + 6} 544L{x + 12} 554' for x in range(704, 830, 12)) + '" fill="none" stroke-width="1.4"/>')
ext.append(''.join(f'<circle class="brl" cx="{x}" cy="539" r="1.6"/>' for x in range(706, 830, 14)))
svg = svg.replace('<g transform="translate(420 640)">', ''.join(ext) + dalmaji() + boat(880, 650, .8) + yonggungsa() + '<g transform="translate(420 640)">', 1)

# West: a second Gamcheon hill (the board's village mirrored), then Busan port.
a = svg.index('<path class="mtl" d="M-10 606')
b = svg.index('<!-- Yongdusan')
c = svg.index('<!-- old downtown blocks')
d = svg.index('<rect class="spk" x="30" y="640"')
village = re.sub(r'<clipPath id="\w+">.*?</clipPath>', '', svg[a:b]) + svg[c:d]
mirror = f'<g transform="translate(-20 0) scale(-1 1)">{village}</g>'
svg = svg[:a] + port() + mirror + boat(-250, 650, .7) + svg[a:]

# The breakwater runs a little further and ends in rounded tetrapods.
svg = svg.replace('<path class="tpsh" d=', '<path class="bw" d="M680 640H740Q754 640 756 652V664H680Z"/><path class="tpsh" d="M680 650H742Q760 660 754 694H680Z"/><path class="tpsh" d=', 1)
svg = svg.replace('<rect class="foam" x="498" y="692"', TETRA[0].replace('translate(520 662)', 'translate(716 662)') + TETRA[0].replace('translate(520 662)', 'translate(742 668)')
                  + TETRA[1].replace('translate(506 680)', 'translate(702 682)') + TETRA[1].replace('translate(506 680)', 'translate(730 684)') + '<rect class="foam" x="498" y="692"', 1)

# The beach across the whole width.
svg = svg.replace('<path class="g1" d="M0 714Q170 704 300 708H420Q540 708 680 712V1400H0Z"/>',
                  f'<path class="g1" d="M{L} 712Q-270 706 0 714Q170 704 300 708H420Q540 708 680 712Q950 718 {R} 710V1400H{L}Z"/>'
                  f'<path class="wet" d="M{L} 712Q-270 706 0 714V728Q-270 720 {L} 726Z"/><path class="wet" d="M680 712Q950 718 {R} 710V724Q950 732 680 728Z"/>', 1)
svg = svg.replace('<ellipse class="g2" cx="40" cy="830"', scallop_foam(-10 - 28 * 21, 22, 716, 721) + scallop_foam(662, 21, 716, 716) + '<ellipse class="g2" cx="40" cy="830"', 1)

# Props on the sand, each wrapped whole so the ground strip keeps or drops it in one piece.
props = []
for cx, cy, rx, ry in ((-420, 960, 160, 54), (-140, 1150, 170, 58), (-430, 1300, 150, 46), (960, 1000, 160, 54), (1100, 1220, 150, 52), (840, 1320, 150, 46)):
    props.append(f'<g><ellipse class="g2" cx="{cx}" cy="{cy}" rx="{rx}" ry="{ry}"/><ellipse class="g3" cx="{cx - 20}" cy="{cy + 22}" rx="{int(rx * .6)}" ry="{int(ry * .6)}"/></g>')
props += [lifeguard(-420, 960), umbrella(-130, 900, 'p3', 5), umbrella(-480, 1180, 'p2', -5), umbrella(-210, 1300, 'p1', 4, towel=False),
          tube(-300, 1080), castle(-90, 1180, .85), seagull(-380, 1360), starfish(-60, 1040, 20, 1.4), starfish(-470, 1050, -10, 1.2),
          shell(-250, 880, 15, .9), shell(-360, 1250, -20, .8), shell(-30, 1380, 10, .85)]
props += [umbrella(820, 880, 'p2', -4), lifeguard(1130, 1020), umbrella(900, 1190, 'p1', 5), umbrella(1160, 1360, 'p3', -6, towel=False),
          tube(1010, 1300), seagull(800, 1080, flip=True), castle(1080, 1380, .7), starfish(980, 900, 30, 1.3), starfish(800, 1330, -20, 1.2),
          shell(1040, 1100, -15, .9), shell(1180, 880, 20, .8), shell(870, 1380, 0, .85)]
svg = svg.replace('<!-- sandcastle -->', '\n'.join(props) + '\n<!-- sandcastle -->', 1)

open(OUT, 'w').write(svg)
print('wrote', os.path.normpath(OUT))
