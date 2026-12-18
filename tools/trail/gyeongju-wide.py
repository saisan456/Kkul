#!/usr/bin/env python3
"""Usage: tools/trail/gyeongju-wide.py, then tools/trail/make-art.py gyeongju.

Widens the approved Gyeongju board to 1760 wide. The board keeps its coordinates (viewBox starts at -540). The left
side carries Tohamsan's range on to snowy Namsan, with the covered Woljeonggyo bridge and its gate pavilions over the
frozen Namcheon; the right side carries Donggung's pavilions and the frozen Wolji pond on, with one of its little
pine islands, and Bunhwangsa's squat stone-brick pagoda on the slope beyond. Along the trail: more burial mounds,
King Muyeol's turtle stele, a stone warrior, persimmon trees, snowy pines and stone lanterns."""
import os
import re

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..', 'Inspiration', 'grammar-trail')
SRC = os.path.join(ROOT, '08-gyeongju-trail.svg')
OUT = os.path.join(ROOT, '08-gyeongju-trail-wide.svg')
L, R = -540, 1220
WW = R - L


def num(v):
    return ('%.1f' % v).rstrip('0').rstrip('.')


svg = open(SRC).read()


def group(start):
    """The inside of the board's group that opens with `start` (no nested groups)."""
    i = svg.index(start) + len(start)
    return svg[i:svg.index('</g>', i)]


PINE = group('<g transform="translate(612 1300) scale(-1 1)">')
SMALL_PINE = group('<g transform="translate(262 612) scale(0.55)">')
LANTERN = group('<g transform="translate(160 1300)">')
i = svg.index('<g transform="translate(0 0)">')
j = svg.index('</g>', svg.index('</g>', svg.index('<g transform="translate(130 1046)">')) + 4)
PERSIMMON = svg[i + len('<g transform="translate(0 0)">'):j]
i = svg.index('<!-- Donggung')
DONGGUNG = re.sub(r'<clipPath id="r\d">.*?</clipPath>\n?', '', svg[i:svg.index('<rect class="st" x="470" y="650"')])

clip_id = [0]


def pine(x, y, s=1.0, flip=False):
    return f'<g transform="translate({num(x)} {num(y)}) scale({-s if flip else s} {s})">{PINE}</g>'


def small_pine(x, y, s=.5):
    return f'<g transform="translate({num(x)} {num(y)}) scale({s})">{SMALL_PINE}</g>'


def lantern(x, y, s=1.0):
    return f'<g transform="translate({num(x)} {num(y)}) scale({s})">{LANTERN}</g>'


def persimmon(x, y):
    """The board's persimmon tree and magpie, its foot moved from (104, 1182) to (x, y)."""
    return f'<g transform="translate({num(x - 104)} {num(y - 1182)})">{PERSIMMON}</g>'


def scallops(x0, x1, y, dip=3.0):
    """A wavy snow edge from x1 back to x0."""
    n = max(2, round((x1 - x0) / 14))
    step = (x1 - x0) / n
    return ''.join(f'Q{num(x1 - (k + .5) * step)} {num(y + (dip if k % 2 == 0 else dip * .4))} {num(x1 - (k + 1) * step)} {num(y)}' for k in range(n))


def roof(a, b, top, h):
    """A tiled roof with upturned eaves over [a, b], its ridge at `top`, snow on the upper slope."""
    clip_id[0] += 1
    cid = f'wr{clip_id[0]}'
    W, yb = b - a, top + h
    d = (f'M{num(a)} {num(yb - .34 * h)}Q{num(a + .1 * W)} {num(yb)} {num(a + .2 * W)} {num(yb)}H{num(b - .2 * W)}'
         f'Q{num(b - .1 * W)} {num(yb)} {num(b)} {num(yb - .34 * h)}L{num(b - .07 * W)} {num(yb - .44 * h)}'
         f'Q{num(b - .2 * W)} {num(yb - .62 * h)} {num(b - .21 * W)} {num(top)}H{num(a + .21 * W)}'
         f'Q{num(a + .2 * W)} {num(yb - .62 * h)} {num(a + .07 * W)} {num(yb - .44 * h)}Z')
    ribs = ''.join(f'M{num(x)} {num(yb - .44 * h)}V{num(yb - 1.5)}' for x in [a + .12 * W + k * 6 for k in range(int(.76 * W / 6) + 1)])
    return (f'<clipPath id="{cid}"><path d="{d}"/></clipPath><path class="gi" d="{d}"/>'
            f'<path class="rib" d="{ribs}" stroke-width="1.1" clip-path="url(#{cid})"/>'
            f'<path class="sn" d="M{num(a - 4)} {num(top - 8)}H{num(b + 4)}V{num(yb - .5 * h)}{scallops(a - 4, b + 4, yb - .5 * h)}Z" clip-path="url(#{cid})"/>'
            f'<rect class="gi2" x="{num(a + .2 * W)}" y="{num(top - 3)}" width="{num(.6 * W)}" height="5" rx="2"/>'
            f'<rect class="sn" x="{num(a + .19 * W)}" y="{num(top - 6)}" width="{num(.62 * W)}" height="5" rx="2.5"/>')


def pavilion(cx, yb, w, h, cols=4):
    """A gate pavilion: dark hall between red posts under a snowy roof."""
    x0 = cx - w / 2
    out = [f'<rect class="ar" x="{num(x0)}" y="{num(yb - h)}" width="{num(w)}" height="{num(h)}"/>']
    out += [f'<rect class="col" x="{num(x0 + k * (w - 4) / (cols - 1))}" y="{num(yb - h)}" width="4" height="{num(h)}"/>' for k in range(cols)]
    out.append(f'<rect class="bd" x="{num(x0 - 2)}" y="{num(yb - h - 4)}" width="{num(w + 4)}" height="5"/>')
    out.append(roof(x0 - w * .32, x0 + w * 1.32, yb - h - 4 - w * .26, w * .26))
    return ''.join(out)


def woljeonggyo(a, b, deck):
    """Woljeonggyo: a long covered bridge on stone piers with a two-story gate pavilion at each end."""
    out = ['<g>']
    out += [f'<path class="st" d="M{num(x - 9)} {deck + 30}V{deck + 6}L{num(x)} {deck}L{num(x + 9)} {deck + 6}V{deck + 30}Z"/>'
            f'<rect class="sts" x="{num(x + 3)}" y="{deck + 4}" width="6" height="26"/>' for x in [a + 50 + k * (b - a - 100) / 4 for k in range(5)]]
    out.append(f'<rect class="sts" x="{a}" y="{deck - 6}" width="{b - a}" height="8"/><rect class="sn" x="{a}" y="{deck - 8}" width="{b - a}" height="3" rx="1.5"/>')
    out += [f'<rect class="col" x="{num(x)}" y="{deck - 30}" width="3" height="24"/>' for x in [a + 34 + k * 16 for k in range(int((b - a - 68) / 16) + 1)]]
    out.append(f'<rect class="bd" x="{a + 30}" y="{deck - 16}" width="{b - a - 60}" height="2.5"/>')
    out.append(roof(a + 24, b - 24, deck - 46, 16))
    for cx in (a + 26, b - 26):
        out.append(f'<rect class="st" x="{cx - 30}" y="{deck - 6}" width="60" height="36"/><rect class="sts" x="{cx + 10}" y="{deck - 6}" width="20" height="36"/>')
        out.append(f'<path class="ar" d="M{cx - 9} {deck + 30}V{deck + 14}A9 9 0 0 1 {cx + 9} {deck + 14}V{deck + 30}Z"/>')
        out.append(pavilion(cx, deck - 6, 40, 26))
        out.append(pavilion(cx, deck - 52, 28, 14, 3))
    return ''.join(out) + '</g>'


def tumulus(cx, y, rx, ry):
    """A royal burial mound under snow, like Daereungwon's."""
    yc = y - ry * .55
    hw = rx * (1 - .55 ** 2) ** .5
    return (f'<g><path class="tum" d="M{num(cx - rx)} {y}A{rx} {ry} 0 0 1 {num(cx + rx)} {y}Z"/>'
            f'<path class="tums" d="M{num(cx + rx * .5)} {num(y - ry * .87)}A{rx} {ry} 0 0 1 {num(cx + rx)} {y}H{num(cx + rx * .62)}Q{num(cx + rx * .7)} {num(y - ry * .4)} {num(cx + rx * .5)} {num(y - ry * .87)}Z"/>'
            f'<path class="sn" d="M{num(cx - hw)} {num(yc)}A{rx} {ry} 0 0 1 {num(cx + hw)} {num(yc)}{scallops(cx - hw, cx + hw, yc, 5)}Z"/>'
            f'<ellipse class="sn" cx="{num(cx - rx * .1)}" cy="{y}" rx="{num(rx * .75)}" ry="3"/></g>')


def turtle_stele(x, y, s=1.0):
    """King Muyeol's stele: a stone turtle carrying the dragon-carved capstone, its tablet long gone."""
    return (f'<g transform="translate({x} {y}) scale({s})"><ellipse class="sh" cx="4" cy="2" rx="62" ry="7"/>'
            '<rect class="st" x="-56" y="-8" width="112" height="8"/><rect class="sts" x="20" y="-8" width="36" height="8"/>'
            '<path class="st" d="M-44 -6Q-48 -18 -40 -20L-34 -6Z M30 -6Q38 -20 46 -16L40 -6Z"/>'
            '<path class="st" d="M44 -22Q60 -30 70 -24Q74 -16 64 -14Q52 -12 44 -14Z"/><circle class="ar" cx="64" cy="-23" r="1.6"/>'
            '<path class="st" d="M-50 -10Q-50 -46 0 -48Q50 -46 50 -10Z"/><path class="sts" d="M20 -46Q50 -40 50 -10H28Q30 -30 20 -46Z"/>'
            '<path class="stj" d="M-34 -16L-24 -34L-6 -40L12 -40L28 -34L38 -16M-24 -34L-14 -16M12 -40L4 -16M28 -34L22 -16M-6 -40L-10 -16" fill="none" stroke-width="1.3"/>'
            '<path class="sn" d="M-34 -42Q0 -52 34 -42Q20 -40 6 -42Q-10 -40 -34 -42Z"/>'
            '<rect class="st" x="-22" y="-80" width="44" height="34" rx="9"/><rect class="sts" x="8" y="-80" width="14" height="34" rx="6"/>'
            '<path class="stj" d="M-14 -56Q-14 -70 -2 -70Q8 -70 6 -60Q4 -54 -4 -58M14 -52Q18 -64 10 -72" fill="none" stroke-width="1.3"/>'
            '<path class="sn" d="M-23 -74Q-22 -84 -12 -84H12Q22 -84 23 -74Q16 -77 8 -74Q0 -78 -8 -74Q-16 -77 -23 -74Z"/></g>')


def muinseok(x, y, s=1.0):
    """A stone warrior standing guard at a royal tomb, hands folded on his sword."""
    return (f'<g transform="translate({x} {y}) scale({s})"><ellipse class="sh" cx="4" cy="2" rx="30" ry="5"/>'
            '<rect class="st" x="-22" y="-10" width="44" height="10"/><rect class="sts" x="8" y="-10" width="14" height="10"/>'
            '<path class="st" d="M-18 -10L-20 -70Q-20 -84 -6 -86H6Q20 -84 20 -70L18 -10Z"/><path class="sts" d="M8 -86Q20 -84 20 -70L18 -10H8Z"/>'
            '<path class="stj" d="M-18 -46H18M-12 -46L-14 -12M12 -46L14 -12" fill="none" stroke-width="1.2"/>'
            '<rect class="sts" x="-2.5" y="-62" width="5" height="40"/><rect class="st2" x="-9" y="-66" width="18" height="7" rx="3"/>'
            '<ellipse class="st" cx="0" cy="-100" rx="14" ry="16"/><path class="sts" d="M6 -114Q14 -108 14 -100Q14 -90 6 -86Q10 -100 6 -114Z"/>'
            '<path class="st2" d="M-15 -104Q-14 -122 0 -122Q14 -122 15 -104Q0 -108 -15 -104Z"/><rect class="ar" x="-6" y="-100" width="3" height="2" rx="1"/><rect class="ar" x="3" y="-100" width="3" height="2" rx="1"/>'
            '<path class="sn" d="M-14 -112Q-12 -126 0 -126Q12 -126 14 -112Q8 -115 3 -112Q-3 -116 -8 -112Q-11 -115 -14 -112Z"/>'
            '<path class="sn" d="M-20 -76Q-16 -86 -6 -86L-6 -82Q-14 -82 -20 -76Z M20 -76Q16 -86 6 -86L6 -82Q14 -82 20 -76Z"/></g>')


def bunhwangsa(x, y):
    """Bunhwangsa's pagoda: three squat stories of dark stone bricks on a wide base, lions at its corners."""
    out = [f'<g transform="translate({x} {y})">', '<rect class="st" x="-50" y="-8" width="100" height="8"/><rect class="sts" x="16" y="-8" width="34" height="8"/>',
           '<rect class="sn" x="-52" y="-11" width="104" height="4" rx="2"/>']
    for lx in (-44, 38):
        out.append(f'<path class="st2" d="M{lx - 5} -10V-18Q{lx} -26 {lx + 6} -20V-10Z"/><circle class="st2" cx="{lx + 4}" cy="-21" r="4"/>')
    yb = -10
    for w, h in ((54, 30), (46, 18), (40, 14)):
        out.append(f'<rect class="cs2" x="{-w / 2}" y="{yb - h}" width="{w}" height="{h}"/><rect class="cs1" x="{-w / 2}" y="{yb - h}" width="{w * .62:.1f}" height="{h}"/>')
        out.append('<path class="csj" d="' + ''.join(f'M{-w / 2} {yb - k * 4}H{w / 2}' for k in range(1, int(h / 4) + 1)) + '" stroke-width="1"/>')
        if w == 54:
            out.append(f'<rect class="ar" x="-6" y="{yb - 22}" width="12" height="14"/><rect class="sts" x="-15" y="{yb - 22}" width="6" height="14"/><rect class="sts" x="9" y="{yb - 22}" width="6" height="14"/>')
        yb -= h
        for k, ww in enumerate((w + 4, w + 8, w + 12)):
            out.append(f'<rect class="cs1" x="{-ww / 2}" y="{yb - 3}" width="{ww}" height="3"/>')
            yb -= 3
        for ww in (w + 8, w + 2):
            out.append(f'<rect class="cs2" x="{-ww / 2}" y="{yb - 3}" width="{ww}" height="3"/>')
            yb -= 3
        out.append(f'<rect class="sn" x="{-(w + 4) / 2}" y="{yb - 2}" width="{w + 4}" height="4" rx="2"/>')
    out.append(f'<path class="st2" d="M-8 {yb}V{yb - 8}H8V{yb}Z"/><circle class="st2" cx="0" cy="{yb - 12}" r="4"/></g>')
    return ''.join(out)


# Canvas
svg = svg.replace('width="680" height="1400" viewBox="0 0 680 1400"', f'width="{WW}" height="1400" viewBox="{L} 0 {WW} 1400"', 1)
svg = svg.replace('<rect x="0" y="0" width="680" height="1400" rx="16"/>', f'<rect x="{L}" y="0" width="{WW}" height="1400" rx="16"/>', 1)
for c, y, h in (('s1', 0, 262), ('s2', 252, 170), ('s3', 412, 300)):
    svg = svg.replace(f'<rect class="{c}" x="0" y="{y}" width="680" height="{h}"/>', f'<rect class="{c}" x="{L}" y="{y}" width="{WW}" height="{h}"/>', 1)
svg = svg.replace('<title>Kkul on the Gyeongju trail</title>', '<title>Gyeongju trail, wide</title>', 1)

# Sky: clouds, stars for the night, falling snow.
STAR = 'M0 -5L1.2 -1.2L5 0L1.2 1.2L0 5L-1.2 1.2L-5 0L-1.2 -1.2Z'
sky = [f'<path class="star" transform="translate({x} {y}) scale({s})" d="{STAR}"/>' for x, y, s in (
    (-480, 60, .8), (-360, 140, .6), (-220, 40, 1), (-90, 200, .6), (760, 70, .8), (880, 180, .6), (1000, 40, 1), (1140, 150, .7))]
sky += [f'<rect class="cl" x="{x}" y="{y}" width="{w}" height="{h}" rx="{num(h / 2)}"/>' for x, y, w, h in (
    (-470, 120, 190, 14), (-420, 142, 110, 10), (-250, 300, 150, 11), (780, 200, 180, 13), (830, 222, 100, 9), (1040, 330, 150, 11))]
svg = svg.replace('<rect class="cl" x="520" y="318" width="150" height="11" rx="5.5"/>',
                  '<rect class="cl" x="520" y="318" width="150" height="11" rx="5.5"/>' + ''.join(sky), 1)
flakes = ''.join(f'<circle class="flake" cx="{x}" cy="{y}" r="{r}"/>' for x, y, r in (
    (-500, 240, 2.5), (-410, 380, 2), (-300, 200, 3), (-160, 330, 2.5), (-60, 420, 2), (-480, 560, 2), (-260, 600, 2.5),
    (720, 300, 2), (820, 420, 3), (940, 260, 2.5), (1060, 380, 2), (1180, 240, 3), (1120, 560, 2), (-420, 820, 3), (-150, 980, 2.5),
    (-350, 1120, 2), (-80, 1300, 2.5), (820, 900, 2.5), (1000, 1060, 3), (1160, 1240, 2), (880, 1360, 2.5)))
svg = svg.replace('<circle class="flake" cx="660" cy="680" r="2.5"/>', '<circle class="flake" cx="660" cy="680" r="2.5"/>' + flakes, 1)

# The far range: Myeonghwalsan to the east beyond Donggung, Namsan to the west beyond Tohamsan.
svg = svg.replace('C644 448 664 470 680 480V640Z"/>', 'C644 448 664 470 680 480C740 516 800 540 860 530C940 516 1000 440 1080 430C1140 424 1190 450 1220 466V640Z"/>', 1)
east_snow = ('<path class="sn" d="M1000 450C1030 436 1054 431 1080 430C1120 428 1160 440 1220 466V482' + scallops(990, 1220, 466, 6).replace('Q', 'Q', 1) + 'Z"/>')
svg = svg.replace('<path class="mt1" d=', east_snow + '\n<path class="mt1" d=', 1)
svg = svg.replace('<path class="mt1" d="M0 640V468C60 428', '<path class="mt1" d="M-540 640V520C-480 490 -420 420 -360 414C-300 410 -260 450 -200 476C-140 500 -60 500 0 468C60 428', 1)
west_snow = '<path class="sn" d="M-440 446C-420 430 -396 416 -360 414C-320 412 -290 432 -266 450' + scallops(-440, -266, 448, 6) + 'Z"/>'

# The low hill runs west under the bridge; Woljeonggyo over the frozen Namcheon.
svg = svg.replace('<path class="hill" d="M0 720V592Q70 578 150 580', f'<path class="hill" d="M{L} 720V632Q-300 616 -120 600Q-60 594 0 592Q70 578 150 580', 1)
namcheon = ('<path class="ice" d="M-560 662Q-300 652 -20 668V692Q-300 678 -560 690Z"/>'
            '<g class="iceh"><rect x="-500" y="672" width="60" height="3" rx="1.5"/><rect x="-330" y="668" width="44" height="3" rx="1.5"/><rect x="-150" y="676" width="56" height="3" rx="1.5"/></g>')
west = west_snow + small_pine(-500, 612, .5) + small_pine(-470, 606, .45) + small_pine(-60, 600, .5) + small_pine(-30, 610, .55)
svg = svg.replace('<g transform="translate(262 612) scale(0.55)">', west + namcheon + woljeonggyo(-470, -150, 668) + '\n<g transform="translate(262 612) scale(0.55)">', 1)

# East: the embankment, two more Donggung pavilions mirrored, Wolji's ice and an island, Bunhwangsa beyond.
svg = svg.replace('<path class="hill2" d="M380 720Q440 620 540 610Q620 604 680 616V720Z"/>',
                  f'<path class="hill2" d="M380 720Q440 620 540 610Q620 604 680 616Q900 640 1060 616Q1160 600 {R} 596V720H380Z"/>' + bunhwangsa(1130, 640), 1)
east = (f'<g transform="translate(1476 0) scale(-1 1)">{DONGGUNG}</g>'
        '<rect class="st" x="680" y="650" width="330" height="42"/>'
        '<path class="stj" d="M680 664H1010M680 678H1010M700 650V664M740 650V664M780 650V664M820 650V664M860 650V664M900 650V664M940 650V664M980 650V664'
        'M720 664V678M760 664V678M800 664V678M840 664V678M880 664V678M920 664V678M960 664V678M1000 664V678M700 678V692M740 678V692M780 678V692M820 678V692M860 678V692M900 678V692M940 678V692M980 678V692"/>'
        '<rect class="sn" x="680" y="646" width="334" height="5" rx="2.5"/>'
        '<path class="hill" d="M1010 692V650Q1080 660 1140 672Q1190 680 1240 676V692Z"/>')
svg = svg.replace('<path class="ice" d="M444 692H680V744H444Z"/>', east + f'<path class="ice" d="M444 692H{R + 20}V770H444Z"/>', 1)
island = ('<g><ellipse class="tum" cx="1120" cy="712" rx="62" ry="12"/><ellipse class="sn" cx="1114" cy="707" rx="54" ry="7"/>'
          + small_pine(1100, 704, .6) + small_pine(1130, 708, .5) + small_pine(1080, 710, .4) + '</g>'
          '<rect class="iceh" x="760" y="700" width="70" height="4" rx="2"/><rect class="iceh" x="900" y="708" width="54" height="4" rx="2"/><rect class="iceh" x="1180" y="726" width="40" height="3" rx="1.5"/>')
svg = svg.replace('<path class="icel" d="M600 696', island + '<path class="icel" d="M600 696', 1)
svg = svg.replace('<path class="tum" d="M-42 712A112 62 0 0 1 182 712Z"/>', tumulus(-560, 718, 76, 42) + '<path class="tum" d="M-42 712A112 62 0 0 1 182 712Z"/>', 1)

# The ground across the whole width.
svg = svg.replace('<path class="g1" d="M0 708Q170 700 300 706H420Q540 712 680 726V1400H0Z"/>',
                  f'<path class="g1" d="M{L} 714Q-270 704 0 708Q170 700 300 706H420Q540 712 680 726Q950 750 {R} 742V1400H{L}Z"/>', 1)

# Props on the ground, each wrapped whole so the ground strip keeps or drops it in one piece.
props = []
for cx, cy, rx, ry in ((-420, 960, 160, 54), (-140, 1150, 170, 58), (-430, 1300, 150, 46), (960, 1000, 160, 54), (1100, 1220, 150, 52), (840, 1320, 150, 46)):
    props.append(f'<g><ellipse class="g2" cx="{cx}" cy="{cy}" rx="{rx}" ry="{ry}"/><ellipse class="g3" cx="{cx - 20}" cy="{cy + 22}" rx="{int(rx * .6)}" ry="{int(ry * .6)}"/></g>')
props += [turtle_stele(-380, 900), muinseok(-90, 930), persimmon(-280, 1170), pine(-110, 1230, .9, flip=True), tumulus(-430, 1340, 80, 44),
          lantern(-200, 1380, .9), pine(-500, 1130, .8)]
props += [pine(800, 950, .8), muinseok(1150, 900), turtle_stele(920, 1180, .95), persimmon(1110, 1160), lantern(780, 1240, .9),
          tumulus(1060, 1380, 90, 46), pine(820, 1390, .75, flip=True)]
svg = svg.replace('<!-- Seokgatap', '\n'.join(props) + '\n<!-- Seokgatap', 1)

open(OUT, 'w').write(svg)
print('wrote', os.path.normpath(OUT))
