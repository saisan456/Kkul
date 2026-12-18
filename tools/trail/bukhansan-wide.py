#!/usr/bin/env python3
"""Usage: tools/trail/bukhansan-wide.py, then tools/trail/make-art.py bukhansan.

Widens the approved Bukhansan board to 1760 wide. The board keeps its coordinates (viewBox starts at -540); the
view is from the west, so the left side carries the range north to Dobongsan and Obongsan with the fortress wall
running to Bukmun, and the right side south along Nojeokbong, Bohyeonbong, Munsubong and Bibong to Daenammun,
with Seoul's haze below."""
import os
import re

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..', 'Inspiration', 'grammar-trail')
SRC = os.path.join(ROOT, '06-bukhansan-trail.svg')
OUT = os.path.join(ROOT, '06-bukhansan-trail-wide.svg')
L, R = -540, 1220
WW = R - L

NEW = {
    'wa': ('#BCC6E4', '#2E3558'), 'wa2': ('#EEF1FA', '#5A6290'),
    'gk1': ('#F2C14E', '#8A6A2E'), 'gk2': ('#E5A938', '#6E5228'), 'gk3': ('#F8D77C', '#A07E3C'),
    'cm': ('#C98A4E', '#6E5040'), 'cm2': ('#5E4030', '#2E2228'), 'cm3': ('#F3D9B0', '#8A7058'),
    'wd': ('#B88A5A', '#4E3C34'), 'wd2': ('#8E6844', '#3A2C28'),
}


def num(v):
    return ('%.1f' % v).rstrip('0').rstrip('.')


svg = open(SRC).read()


def grab(start, end):
    """A run of the board's own markup, from the element that starts with `start` to the one that ends with `end`."""
    i = svg.index(start)
    j = svg.index(end, i) + len(end)
    return svg[i:j]


MAPLE = re.search(r'<g transform="translate\(110 782\) scale\(1\)">(.*?)</g>', svg).group(1)
CHIP = ('<path class="cm" d="M6 0Q24 0 22 -16Q20 -28 30 -30Q22 -22 26 -12Q28 2 10 4Z" />'
        '<ellipse class="cm" cx="0" cy="-6" rx="8" ry="10" /><ellipse class="cm3" cx="-3" cy="-4" rx="4" ry="6" />'
        '<circle class="cm" cx="-2" cy="-18" r="6" /><circle class="cm2" cx="-5" cy="-19" r="1.3" />'
        '<path class="cm2" d="M-1 -22L1 -27L3 -21Z" /><rect class="cm2" x="2.6" y="-14" width="1.6" height="14" rx=".8" />'
        '<rect class="cm2" x="5.6" y="-12" width="1.4" height="11" rx=".7" /><ellipse class="cm3" cx="-6" cy="-6" rx="2.5" ry="1.6" /></g></g>')
ROCK = re.search(r'<g transform="translate\(520 968\) scale\(1.1\)">(.*?)</g>', svg).group(1)
PINE = re.search(r'<g transform="translate\(60 1010\) scale\(1 1\)">(.*?)</g>', svg).group(1)
BIRD = 'M-15 0Q-8 -7 0 0Q8 -7 15 0Q8 -3 0 3Q-8 -3 -15 0Z'
GATE_BASE = grab('<path class="st" d="M282 522', '<rect class="wc2" x="296" y="468" width="66" height="4" />')
GATE_FULL = grab('<path class="st" d="M282 522', '<path class="roof" d="M304 411Q329 407 354 411L357 405Q329 403 301 405Z" />')


def maple(x, y, s=1.0):
    return f'<g transform="translate({num(x)} {num(y)}) scale({s})">{MAPLE}</g>'


def rock(x, y, s=1.0):
    return f'<g transform="translate({num(x)} {num(y)}) scale({s})">{ROCK}</g>'


def pine(x, y, flip=False, s=1.0):
    return f'<g transform="translate({num(x)} {num(y)}) scale({-s if flip else s} {s})">{PINE}</g>'


def gate(markup, x, y, s):
    """The board's gate moved so its spot on the wall (329, 500) lands on (x, y)."""
    return f'<g transform="translate({num(x)} {num(y)}) scale({s}) translate(-329 -500)">{markup}</g>'


def ginkgo(x, y, s=1.0):
    t = lambda v: num(v * s)
    return (f'<g transform="translate({num(x)} {num(y)})"><ellipse class="sh" cx="{t(4)}" cy="{t(44)}" rx="{t(26)}" ry="{t(5)}" />'
            f'<rect class="trunk" x="{t(-4)}" y="{t(0)}" width="{t(8)}" height="{t(44)}" />'
            f'<ellipse class="gk2" cx="0" cy="{t(-8)}" rx="{t(28)}" ry="{t(22)}" /><ellipse class="gk1" cx="{t(-4)}" cy="{t(-30)}" rx="{t(23)}" ry="{t(22)}" />'
            f'<ellipse class="gk1" cx="{t(6)}" cy="{t(-14)}" rx="{t(20)}" ry="{t(16)}" /><ellipse class="gk3" cx="{t(-2)}" cy="{t(-50)}" rx="{t(15)}" ry="{t(16)}" />'
            f'<ellipse class="gk3" cx="{t(-12)}" cy="{t(-28)}" rx="{t(8)}" ry="{t(9)}" /></g>')


def dolttap(x, y, n=5, s=1.0):
    """A hiker's stacked-stone tower: flat stones, each a little smaller than the one under it."""
    out, top = [f'<ellipse class="sh" cx="{num(x + 2)}" cy="{num(y + 1)}" rx="{num(20 * s)}" ry="{num(4 * s)}" />'], y
    for i in range(n):
        w, h = (17 - i * 2.4) * s, (6.5 - i * .5) * s
        cls = ('rb', 'rl', 'rs')[i % 3] if i % 2 == 0 else 'rl'
        out.append(f'<ellipse class="{cls}" cx="{num(x + (i % 2) * 1.5 - .7)}" cy="{num(top - h)}" rx="{num(w)}" ry="{num(h)}" />')
        top -= h * 1.6
    return '<g>' + ''.join(out) + '</g>'


def chipmunk(x, y):
    return f'<g>{rock(x - 40, y, .8)}<g transform="translate({x} {y - 30}) scale(1.7)">' + CHIP


def signpost(x, y):
    return (f'<g transform="translate({x} {y})"><ellipse class="sh" cx="2" cy="1" rx="18" ry="4" />'
            '<rect class="wd2" x="-3" y="-64" width="6" height="64" />'
            '<path class="wd" d="M-2 -60H26L34 -54L26 -48H-2Z" /><path class="wd" d="M2 -44H-24L-32 -38L-24 -32H2Z" />'
            '<rect class="wd2" x="4" y="-55" width="18" height="1.6" /><rect class="wd2" x="-22" y="-39" width="18" height="1.6" /></g>')


def jeongja(x, y):
    """A small resting pavilion on a stone base: posts, a bench floor, an upturned tiled roof."""
    return (f'<g transform="translate({x} {y})"><ellipse class="sh" cx="2" cy="2" rx="56" ry="8" />'
            '<rect class="st" x="-46" y="-12" width="92" height="12" /><rect class="wd" x="-44" y="-20" width="88" height="8" />'
            '<g class="wd2"><rect x="-40" y="-70" width="6" height="58" /><rect x="34" y="-70" width="6" height="58" /><rect x="-3" y="-70" width="6" height="50" /></g>'
            '<rect class="dan" x="-44" y="-74" width="88" height="5" />'
            '<path class="roof" d="M-66 -78Q-50 -70 -36 -72H36Q50 -70 66 -78Q50 -80 40 -90L30 -104H-30L-40 -90Q-50 -80 -66 -78Z" />'
            '<path class="eg" d="M-62 -77Q-48 -70 -36 -71H36Q48 -70 62 -77" fill="none" stroke-width="2" /></g>')


def iljumun(x, y):
    """Jingwansa's entrance gate: one row of pillars under a heavy tiled roof with painted brackets."""
    return (f'<g transform="translate({x} {y})"><ellipse class="sh" cx="2" cy="2" rx="60" ry="7" />'
            '<g class="st"><rect x="-38" y="-6" width="14" height="6" /><rect x="24" y="-6" width="14" height="6" /></g>'
            '<g class="col"><rect x="-35" y="-62" width="8" height="56" /><rect x="27" y="-62" width="8" height="56" /></g>'
            '<rect class="dan" x="-46" y="-70" width="92" height="9" /><rect class="pav" x="-12" y="-68" width="24" height="6" />'
            '<path class="roof" d="M-74 -72Q-56 -62 -40 -66H40Q56 -62 74 -72Q56 -74 46 -86L36 -100H-36L-46 -86Q-56 -74 -74 -72Z" />'
            '<path class="eg" d="M-70 -71Q-54 -63 -40 -65H40Q54 -63 70 -71" fill="none" stroke-width="2" />'
            '<path class="roof2" d="M-36 -100L-30 -108H30L36 -100Z" /></g>')


def pagoda(x, y, s=1.0):
    """A three-story stone pagoda on a two-tier base."""
    t = lambda v: num(v * s)
    out = [f'<g transform="translate({x} {y})"><ellipse class="sh" cx="2" cy="1" rx="{t(26)}" ry="{t(5)}" />',
           f'<rect class="st" x="{t(-22)}" y="{t(-10)}" width="{t(44)}" height="{t(10)}" /><rect class="wc2" x="{t(-24)}" y="{t(-13)}" width="{t(48)}" height="{t(4)}" />',
           f'<rect class="st" x="{t(-17)}" y="{t(-24)}" width="{t(34)}" height="{t(11)}" /><rect class="wc2" x="{t(-19)}" y="{t(-27)}" width="{t(38)}" height="{t(4)}" />']
    yb, w, h = -27, 11, 14
    for i in range(3):
        out.append(f'<rect class="st" x="{t(-w)}" y="{t(yb - h)}" width="{t(2 * w)}" height="{t(h)}" />'
                   f'<path class="wc2" d="M{t(-w - 9)} {t(yb - h)}L{t(-w - 4)} {t(yb - h - 5)}H{t(w + 4)}L{t(w + 9)} {t(yb - h)}Z" />')
        yb, w, h = yb - h - 5, w - 2, h - 3
    out.append(f'<rect class="wj" x="{t(-1.5)}" y="{t(yb - 12)}" width="{t(3)}" height="{t(12)}" /></g>')
    return ''.join(out)


def waterfall(x, y):
    """Water sliding over a granite slab into a rock pool, the way Bukhansan's valleys look."""
    return (f'<g transform="translate({x} {y})">'
            '<path class="rb" d="M-70 0C-74 -30 -56 -58 -20 -62C10 -66 40 -56 54 -36C62 -24 62 -10 60 0Z" />'
            '<path class="rl" d="M-70 0C-74 -30 -56 -58 -20 -62C-34 -50 -44 -30 -44 0Z" />'
            '<path class="rs" d="M60 0C62 -12 60 -26 52 -38C50 -24 46 -10 40 0Z" />'
            '<path class="wa" d="M-12 -60Q-16 -30 -22 -4H18Q10 -30 12 -60Z" />'
            '<g class="wa2"><rect x="-8" y="-56" width="3" height="40" rx="1.5" /><rect x="2" y="-52" width="2.5" height="30" rx="1.25" /></g>'
            '<ellipse class="wa" cx="-2" cy="6" rx="64" ry="14" /><ellipse class="wa2" cx="-4" cy="2" rx="28" ry="4" />'
            '<rect class="wa2" x="20" y="10" width="30" height="2.5" rx="1.25" /><rect class="wa2" x="-50" y="12" width="22" height="2.5" rx="1.25" />'
            + rock_at(-86, 18, .7) + rock_at(40, 22, .55) + '</g>')


def rock_at(x, y, s):
    return f'<g transform="translate({num(x)} {num(y)}) scale({s})">{ROCK}</g>'


def peak(base, light, dark, cracks=()):
    out = f'<path class="pb" d="{base}" /><path class="pl" d="{light}" /><path class="pd" d="{dark}" />'
    if cracks:
        out += '<g class="pk">' + ''.join(f'<path d="{c}" />' for c in cracks) + '</g>'
    return out


# Canvas
svg = svg.replace('<svg width="680" viewBox="0 0 680 1400"', f'<svg width="{WW}" viewBox="{L} 0 {WW} 1400"', 1)
svg = svg.replace('<rect x="0" y="0" width="680" height="1400" rx="16" />', f'<rect x="{L}" y="0" width="{WW}" height="1400" rx="16" />', 1)
for c, y, h in (('s1', 0, 260), ('s2', 250, 170), ('s3', 410, 200)):
    svg = svg.replace(f'<rect class="{c}" x="0" y="{y}" width="680" height="{h}" />', f'<rect class="{c}" x="{L}" y="{y}" width="{WW}" height="{h}" />', 1)
svg = svg.replace('<title>Kkul on the Bukhansan trail</title>', '<title>Bukhansan trail, wide</title>', 1)

# Style: the new classes, light then dark, and the dark ones again for prefers-color-scheme.
light = ''.join(f'.{k}{{fill:{l}}}' for k, (l, d) in NEW.items())
dark = ''.join(f'[data-mode="dark"] .{k}{{fill:{d}}}' for k, (l, d) in NEW.items())
media = '@media (prefers-color-scheme:dark){' + ''.join(f':root:not([data-mode]) .{k}{{fill:{d}}}' for k, (l, d) in NEW.items()) + '}'
svg = svg.replace('</style>', light + dark + media + '</style>', 1)

# Sky: more clouds and birds.
cl = lambda x, y, w, h: f'<rect class="cl" x="{x}" y="{y}" width="{w}" height="{h}" rx="{num(h / 2)}" />'
sky = [cl(-480, 110, 190, 14), cl(-420, 130, 110, 10), cl(-250, 250, 150, 12), cl(780, 150, 180, 13), cl(840, 170, 100, 9),
       cl(1040, 80, 150, 12), cl(1080, 98, 90, 8)]
sky += [f'<path class="bird" transform="translate({x} {y}) scale({s})" d="{BIRD}" />'
        for x, y, s in ((-320, 190, .8), (-296, 178, .55), (-344, 200, .5), (960, 250, .75), (984, 238, .5))]
anchor = '<rect class="cl" x="530" y="114" width="100" height="9" rx="4.5" />'
svg = svg.replace(anchor, anchor + '\n' + ''.join(sky), 1)

# The far ridge carries on both ways.
svg = svg.replace('<path class="far" d="M0 470L60 438', f'<path class="far" d="M{L} 452L-470 430L-400 448L-330 422L-260 444L-190 426L-120 446L-60 432L0 470L60 438', 1)
svg = svg.replace('L610 428L680 450V600H0Z" />', f'L610 428L680 450L750 432L830 452L900 430L980 448L1060 434L1140 452L{R} 440V600H{L}Z" />', 1)

# Seoul's haze to the south, far behind the ridge.
haze = ('<g class="far" opacity=".9">' + ''.join(f'<rect x="{x}" y="{y}" width="{w}" height="{560 - y}" />' for x, y, w in (
    (1010, 486, 18), (1032, 470, 14), (1050, 494, 22), (1078, 462, 12), (1094, 480, 20), (1140, 474, 16), (1160, 490, 22), (1186, 466, 14), (1204, 484, 18))) + '</g>')

# North: Obongsan's five peaks with balanced boulders, Seoninbong's great dome, Jaunbong and Manjangbong's spires.
north = []
north.append('<g transform="translate(14 -46)">')
north.append(peak('M-560 560L-556 470Q-548 446 -534 454Q-526 430 -512 446Q-502 424 -488 442Q-478 428 -466 446Q-456 436 -446 456L-438 560Z',
                  'M-560 560L-556 470Q-548 446 -534 454Q-540 480 -540 560Z',
                  'M-466 446Q-456 436 -446 456L-438 560H-460Q-458 500 -466 446Z'))
north.append('<g class="rb">' + ''.join(f'<ellipse cx="{x}" cy="{y}" rx="{rx}" ry="{ry}" />' for x, y, rx, ry in (
    (-534, 450, 6, 5), (-512, 441, 7, 5.5), (-488, 437, 6, 5), (-466, 441, 6.5, 5), (-447, 452, 5, 4))) + '</g>'
    + '<g class="pl">' + ''.join(f'<ellipse cx="{x}" cy="{y}" rx="{rx}" ry="{ry}" />' for x, y, rx, ry in (
    (-536, 449, 3, 2.5), (-514, 440, 3.5, 3), (-490, 436, 3, 2.5), (-468, 440, 3, 2.5))) + '</g>')
north.append('</g>')
north.append(peak('M-436 560C-436 470 -420 384 -392 352C-376 334 -356 338 -346 366C-336 398 -334 480 -332 560Z',
                  'M-436 560C-436 470 -420 384 -392 352C-386 346 -378 342 -372 342C-394 366 -408 430 -410 560Z',
                  'M-346 366C-336 398 -334 480 -332 560H-360C-360 470 -356 410 -346 366Z',
                  ('M-384 370C-388 410 -390 450 -388 500L-384 500C-386 450 -384 410 -380 372Z', 'M-364 360C-364 400 -362 440 -360 480L-356 480C-358 440 -360 400 -360 362Z')))
north.append(peak('M-336 560L-314 430L-300 390L-288 344L-278 360L-266 330L-254 352L-240 318L-228 346L-216 376L-198 446L-180 560Z',
                  'M-336 560L-314 430L-300 390L-288 344L-292 386L-300 440L-306 560Z M-266 330L-262 370L-270 400L-272 360Z',
                  'M-240 318L-228 346L-216 376L-198 446L-180 560H-212L-220 430L-232 360Z',
                  ('M-258 380L-262 440L-258 440Z', 'M-292 400L-296 460L-292 460Z')))
north.append('<rect class="mist" x="-520" y="520" width="200" height="12" rx="6" /><rect class="mist" x="-300" y="536" width="180" height="10" rx="5" />')

# South: Nojeokbong's round crown, Bohyeonbong, Munsubong's rocky crest, Bibong with King Jinheung's stele.
south = [haze]
south.append(peak('M640 560L668 440Q686 372 724 360Q756 356 770 400L800 560Z',
                  'M640 560L668 440Q686 372 724 360Q700 390 690 450L680 560Z',
                  'M770 400L800 560H772L762 440Z',
                  ('M716 384C712 420 712 460 714 500L718 500C716 460 716 420 720 386Z',)))
south.append(peak('M780 560L812 452L836 404L850 382L862 400L884 444L912 560Z',
                  'M780 560L812 452L836 404L850 382L842 420L828 470L816 560Z',
                  'M862 400L884 444L912 560H884L874 470Z'))
south.append(peak('M900 560L922 470L934 430L944 414L952 428L960 404L970 424L980 410L990 432L1004 462L1030 560Z',
                  'M900 560L922 470L934 430L944 414L940 446L930 500L926 560Z M960 404L958 440L954 420Z',
                  'M990 432L1004 462L1030 560H1002L994 470Z'))
south.append(peak('M1060 560L1090 482Q1106 456 1124 452Q1146 452 1158 478L1190 560Z',
                  'M1060 560L1090 482Q1106 456 1124 452Q1106 470 1098 500L1090 560Z',
                  'M1158 478L1190 560H1164L1152 500Z'))
south.append('<rect class="st" x="1120" y="436" width="6" height="16" /><rect class="wc2" x="1118" y="432" width="10" height="5" rx="1" />')
south.append('<rect class="mist" x="700" y="524" width="220" height="12" rx="6" /><rect class="mist" x="1000" y="540" width="200" height="10" rx="5" />')
svg = svg.replace('<path class="r1" d=', '\n'.join(north + south) + '\n<path class="r1" d=', 1)

# The wall runs on: north to Bukmun in a saddle, south to Daenammun.
WALL = 'M0 540Q120 480 230 496Q330 512 420 482Q540 448 680 492'
LEFT = 'M-540 470C-460 460 -330 556 -230 556S-40 560 0 540'
RIGHT = 'C740 511 800 526 860 526S1120 450 1220 452'
FULL = 'M-540 470C-460 460 -330 556 -230 556S-40 560 0 540Q120 480 230 496Q330 512 420 482Q540 448 680 492' + RIGHT
svg = svg.replace(f'd="{WALL}"', f'd="{FULL}"')
old_r1 = re.search(r'<path class="r1" d="[^"]*" />', svg).group(0)
svg = svg.replace(old_r1, f'<path class="r1" transform="translate(0 8)" d="{FULL}V632H{L}Z" />', 1)
gates = gate(GATE_BASE, -230, 556, .62) + gate(GATE_FULL, 860, 526, .62)
last_wall = '<path class="wm" transform="translate(0 -12)"'
i = svg.index(last_wall)
j = svg.index('/>', i) + 2
svg = svg[:j] + '\n' + gates + svg[j:]
svg = svg.replace('<rect class="mist" x="500" y="548" width="200" height="10" rx="5" />',
                  '<rect class="mist" x="500" y="548" width="200" height="10" rx="5" /><rect class="mist" x="-480" y="566" width="240" height="12" rx="6" /><rect class="mist" x="780" y="556" width="260" height="12" rx="6" /><rect class="mist" x="1060" y="574" width="180" height="10" rx="5" />', 1)

# The lower ridge, both rows of pines and the ground, across the whole width.
old_r2 = re.search(r'<path class="r2" d="[^"]*" />', svg).group(0)
svg = svg.replace(old_r2, f'<path class="r2" d="M{L} 586Q-400 560 -270 584Q-120 612 0 604Q100 566 200 580Q300 594 380 566Q480 536 580 564Q640 578 680 568Q850 540 1000 572Q1120 596 {R} 576V720H{L}Z" />', 1)
tips1 = [600, 588, 606, 592, 610, 596, 586, 604, 594, 608, 590, 602, 592, 606, 588, 600, 594, 608, 590, 600]
tips2 = [646, 640, 626, 646, 632, 648, 636, 650, 640, 652, 636, 648, 630, 644, 628, 646, 634, 644, 632]


def row(x0, x1, step, half, base, tips):
    d, i, x = '', 0, x0
    while x < x1:
        d += f'M{x} {base}L{x + half} {tips[i % len(tips)]}L{x + 2 * half} {base}Z'
        x, i = x + step, i + 1
    return d


svg = re.sub(r'(<path class="trees" d=")([^"]*)(")', lambda m: m.group(1) + row(-552, -8, 34, 18, 668, tips1[3:] + tips1[:3]) + m.group(2) + row(706, R + 20, 34, 18, 668, tips1[7:] + tips1[:7]) + m.group(3), svg, count=1)
svg = re.sub(r'(<path class="trees2" d=")([^"]*)(")', lambda m: m.group(1) + row(-555, -35, 40, 22, 712, tips2[5:] + tips2[:5]) + m.group(2) + row(725, R + 20, 40, 22, 712, tips2[2:] + tips2[:2]) + m.group(3), svg, count=1)
svg = svg.replace('<path class="g1" d="M0 706Q170 690 340 702T680 696V1400H0Z" />',
                  f'<path class="g1" d="M{L} 704Q-270 716 0 706Q170 690 340 702T680 696Q950 686 {R} 704V1400H{L}Z" />', 1)

# Props on the ground, each wrapped whole so the ground strip keeps or drops it in one piece.
props = []
for cx, cy, rx, ry in ((-420, 900, 160, 54), (-150, 1110, 170, 58), (-430, 1300, 150, 48), (1000, 940, 160, 54), (1110, 1180, 170, 58), (840, 1320, 150, 46)):
    props.append(f'<g><ellipse class="g2" cx="{cx}" cy="{cy}" rx="{rx}" ry="{ry}" /><ellipse class="g3" cx="{cx - 20}" cy="{cy + 22}" rx="{int(rx * .6)}" ry="{int(ry * .6)}" /></g>')
# North: the rock pool under its little falls, dolttap, a ginkgo, maples, pines, a chipmunk on its boulder.
props.append(waterfall(-330, 770))
props += [dolttap(-180, 860, 6), dolttap(-160, 872, 4, .7), dolttap(-470, 1150, 5, .9),
          ginkgo(-300, 1000), ginkgo(-500, 960, .8), maple(-110, 960, .95), maple(-420, 1220), maple(-250, 1330, .8),
          pine(-60, 1260, s=.9), chipmunk(-150, 1210), rock(-360, 1100, .8), rock(-520, 1370, .6)]
# South: Jingwansa's iljumun with its pagoda beyond, a signpost and wooden steps, a jeongja under a red pine.
props += [pagoda(1000, 774, .95), iljumun(900, 790), signpost(780, 960), jeongja(1040, 1170), pine(1150, 1200, flip=True),
          maple(800, 1100, .9), maple(1170, 930, .9), ginkgo(930, 1290, .85), dolttap(1160, 1360, 5, .8), rock(760, 1250, .7), rock(1060, 1370, .7),
          maple(1150, 1330, .75)]
# Fallen leaves.
for i, (x, y) in enumerate(((-240, 880), (-420, 1040), (-90, 1180), (-300, 1260), (860, 1000), (1000, 1100), (900, 1220), (1180, 1080))):
    props.append(f'<ellipse class="m{i % 3 + 1}" cx="{x}" cy="{y}" rx="5" ry="3" transform="rotate({(i * 37) % 120 - 60} {x} {y})" />')
svg = svg.replace('\n<ellipse class="sh" cx="345" cy="787"', '\n' + '\n'.join(props) + '\n<ellipse class="sh" cx="345" cy="787"', 1)

open(OUT, 'w').write(svg)
print('wrote', os.path.normpath(OUT))
