#!/usr/bin/env python3
"""Usage: tools/trail/seoul-wide.py, then tools/trail/make-art.py seoul.

Widens the approved Seoul board to 1760 wide: the board keeps its coordinates (viewBox starts at -540),
the sky, ridge, bridge, river and ground carry on, and the west (Yeouido) and east (Jamsil) sides get their own art."""
import os

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..', 'Inspiration', 'grammar-trail')
SRC = os.path.join(ROOT, '05-seoul-trail.svg')
OUT = os.path.join(ROOT, '05-seoul-trail-wide.svg')
L, R = -540, 1220  # the new edges
WW = R - L

# New classes: light, dark.
NEW = {
    'gold': ('#E6B465', '#3E3A5C'), 'goldh': ('#F3D396', '#4C4768'),
    'dome': ('#A3A6C4', '#2C2F52'),
    'gate': ('#EEDDC2', '#3A3A5E'),
    'bird': ('#C98470', '#4E4F78'),
    'pth': ('#F7E0B4', '#322A42'),
    'fy': ('#F4C84A', '#7E6332'), 'fy2': ('#E3AE34', '#66502C'),
    'fys': ('#F4C84A', '#8A6C34'), 'fy2s': ('#E0A830', '#66502C'),
    'bk': ('#EE8A44', '#A8602E'),
    'bks': ('#5E6F96', '#8E98BE'),
    'mat': ('#EE9E8C', '#5E3C4C'), 'mat2': ('#FBEBD6', '#7A5468'),
    'tent': ('#FBF1E0', '#585070'), 'tent2': ('#E7C9A8', '#3A3450'),
}
STROKE = {'bird', 'bks', 'fys', 'fy2s'}


def css(dark):
    out = []
    for k, (l, d) in NEW.items():
        prop = 'stroke' if k in STROKE else 'fill'
        out.append('{sel}.'+k+'{'+prop+':'+(d if dark else l)+'}')
    return out


def num(v):
    return ('%.1f' % v).rstrip('0').rstrip('.')


def scallops(x0, x1, y=578, step=26, seed=0):
    """A riverside tree line like the board's own, from x0 to x1."""
    d = f'M{x0} {y + 8}'
    x, i = x0, seed
    while x < x1:
        nx = min(x + step, x1)
        top = y - 14 - (6 if i % 3 == 0 else 2 if i % 3 == 1 else 0)
        d += f'Q{num((x + nx) / 2)} {top} {nx} {y - 2 + (i % 2) * 2}'
        x, i = nx, i + 1
    return f'<path class="trees" d="{d}V{y + 14}H{x0}Z" />'


def cherry(x, base, s=1.0, flip=False):
    a, b = ('blos', 'blos2') if not flip else ('blos2', 'blos')
    t = lambda v: num(v * s)
    return (f'<g transform="translate({num(x)} {num(base)})">'
            f'<rect class="trunk" x="{t(-4)}" y="{t(-34)}" width="{t(8)}" height="{t(34)}" />'
            f'<circle class="{a}" cx="{t(-10)}" cy="{t(-42)}" r="{t(20)}" /><circle class="{a}" cx="{t(14)}" cy="{t(-48)}" r="{t(22)}" />'
            f'<circle class="{b}" cx="0" cy="{t(-64)}" r="{t(18)}" /></g>')


def forsythia(x, y, s=1.0):
    """A forsythia bush: yellow sprays arching out of one root, not a ball."""
    t = lambda v: num(v * s)
    sprays = [(-30, -6, -18, -30), (-22, -16, -8, -34), (-6, -26, 2, -36), (10, -24, 12, -34), (24, -14, 20, -30), (32, -4, 28, -22)]
    back = ''.join(f'<path d="M0 0Q{t(cx)} {t(cy - 6)} {t(ex)} {t(ey + 2)}" />' for ex, ey, cx, cy in sprays[::2])
    front = ''.join(f'<path d="M0 0Q{t(cx)} {t(cy)} {t(ex)} {t(ey)}" />' for ex, ey, cx, cy in sprays)
    return (f'<g transform="translate({num(x)} {num(y)})"><ellipse class="g2" cx="0" cy="1" rx="{t(30)}" ry="{t(5)}" />'
            f'<g class="fy2s" fill="none" stroke-width="{t(7)}" stroke-linecap="round">{back}</g>'
            f'<g class="fys" fill="none" stroke-width="{t(5)}" stroke-linecap="round">{front}</g></g>')


def bench(x, y):
    return (f'<g transform="translate({x} {y})"><ellipse class="g2" cx="2" cy="4" rx="34" ry="7" />'
            '<rect class="trunk" x="-24" y="-30" width="48" height="6" rx="2" /><rect class="trunk" x="-26" y="-16" width="52" height="6" rx="2" />'
            '<rect class="ks" x="-22" y="-24" width="4" height="26" /><rect class="ks" x="18" y="-24" width="4" height="26" /></g>')


def bike(x, y):
    return (f'<g transform="translate({x} {y})"><ellipse class="g2" cx="0" cy="12" rx="34" ry="6" />'
            '<g class="bks" fill="none" stroke-width="2.5" stroke-linecap="round" stroke-linejoin="round">'
            '<circle cx="-16" cy="0" r="11" /><circle cx="17" cy="0" r="11" />'
            '<path d="M-16 0L-4 -16H12L17 0M-4 -16L3 0L12 -16M-8 -21H0M12 -16L10 -23H16" /></g>'
            '<path class="mat2" d="M15 -26H25L23 -19H17Z" /></g>')


def picnic(x, y):
    return (f'<g transform="translate({x} {y})"><path class="mat" d="M-64 0L-42 -28H34L12 0Z" />'
            '<path class="mat2" d="M-49 0L-27 -28H-17L-39 0ZM-24 0L-2 -28H8L-14 0Z" />'
            '<ellipse class="g2" cx="58" cy="2" rx="40" ry="7" />'
            '<path class="tent" d="M22 0Q30 -48 58 -50Q88 -48 96 0Z" /><path class="tent2" d="M50 0L58 -30L66 0Z" />'
            '<path class="tent2" d="M58 -50Q74 -42 82 -20L96 0H90Q82 -34 58 -50Z" opacity=".55" /></g>')


def swan(x, y):
    return (f'<g transform="translate({x} {y})"><rect class="rl" x="-26" y="2" width="52" height="3" rx="1.5" />'
            '<path class="sail" d="M-22 0Q-26 -10 -14 -13H10Q20 -13 22 -6L20 0Z" />'
            '<path class="sail" d="M-6 -14Q-6 -24 4 -24H10V-13Z" />'
            '<path d="M12 -12Q20 -22 14 -30Q10 -36 15 -39" class="swn" fill="none" stroke-width="6" stroke-linecap="round" />'
            '<circle class="sail" cx="16" cy="-39" r="5" /><path class="bk" d="M20 -41L27 -38L20 -36Z" /></g>')


def bird(x, y, s=1.0):
    return f'<path class="bird" fill="none" stroke-width="2" stroke-linecap="round" d="M{x} {y}q{num(4*s)} {num(-4*s)} {num(8*s)} 0q{num(4*s)} {num(-4*s)} {num(8*s)} 0" />'


def cloud(x, y, w, h):
    return f'<rect class="cl" x="{x}" y="{y}" width="{w}" height="{h}" rx="{num(h/2)}" />'


svg = open(SRC).read()

# Canvas
svg = svg.replace('<svg width="680" viewBox="0 0 680 1400"', f'<svg width="{WW}" viewBox="{L} 0 {WW} 1400"', 1)
svg = svg.replace('<rect x="0" y="0" width="680" height="1400" rx="16" />', f'<rect x="{L}" y="0" width="{WW}" height="1400" rx="16" />', 1)
for c, y, h in (('s1', 0, 240), ('s2', 230, 170), ('s3', 390, 200)):
    svg = svg.replace(f'<rect class="{c}" x="0" y="{y}" width="680" height="{h}" />', f'<rect class="{c}" x="{L}" y="{y}" width="{WW}" height="{h}" />', 1)
svg = svg.replace('<title>Kkul pressing his checkpoint</title>', '<title>Seoul trail, wide</title>', 1)

# Style: new classes in all three places.
light = ''.join(s.replace('{sel}', '') for s in css(False))
dark = ''.join(s.replace('{sel}', '[data-mode="dark"] ') for s in css(True))
media = ''.join(s.replace('{sel}', ':root:not([data-mode]) ') for s in css(True))
svg = svg.replace('.bgc{fill:#EFD3A4}\n', '.bgc{fill:#EFD3A4}' + light + '.swn{stroke:#FBF1E0}\n', 1)
svg = svg.replace('[data-mode="dark"] .bgc{fill:#2A2338}\n', '[data-mode="dark"] .bgc{fill:#2A2338}' + dark + '[data-mode="dark"] .swn{stroke:#D8CDB8}\n', 1)
svg = svg.replace(':root:not([data-mode]) .bgc{fill:#2A2338}}', ':root:not([data-mode]) .bgc{fill:#2A2338}' + media + ':root:not([data-mode]) .swn{stroke:#D8CDB8}}', 1)

# Sky: more clouds and a flock of birds over Jamsil.
sky = [cloud(-470, 140, 180, 14), cloud(-410, 160, 110, 10), cloud(-300, 318, 160, 12), cloud(-230, 336, 90, 8),
       cloud(760, 104, 170, 13), cloud(820, 123, 100, 9), cloud(990, 244, 190, 12), cloud(1060, 262, 110, 9)]
sky += [bird(850, 372, 1.1), bird(876, 360, 1.3), bird(900, 380, 1.0), bird(924, 366, 1.2), bird(950, 384, .9), bird(972, 372, .8)]
anchor = '<rect class="cl" x="500" y="318" width="120" height="9" rx="4.5" />'
svg = svg.replace(anchor, anchor + '\n' + ''.join(sky), 1)

# Far ridge carries on both ways; Namsan gets its western foot back.
svg = svg.replace('<path class="far" d="M0 470L70 430',
                  f'<path class="far" d="M{L} 456L-470 432L-390 448L-300 420L-210 446L-120 426L-50 452L0 470L70 430', 1)
svg = svg.replace('L560 425L680 460V560H0Z" />', f'L560 425L680 460L770 440L850 456L930 434L1020 458L1110 438L{R} 454V560H{L}Z" />', 1)
svg = svg.replace('<path class="nam" d="M0 560V450Q90 400', '<path class="nam" d="M-170 560C-110 532 -60 484 0 450Q90 400', 1)

# East hills behind Jamsil: Achasan small and round, Namhansan broad, both behind the city.
hills = (f'<path class="nam" d="M690 560Q730 520 790 508Q850 510 896 560Z" opacity=".85" />'
         f'<path class="nam" d="M880 560Q950 492 1050 474Q1140 462 {R} 490V560Z" />')
svg = svg.replace('<rect class="twd" x="196" y="268"', hills + '\n<rect class="twd" x="196" y="268"', 1)

# West: Yeouido. The National Assembly at the island's west end, the 63 Building's gold tower, Parc.1 and IFC.
west = []
west.append('<g class="sky2"><rect x="-258" y="440" width="30" height="130" /><rect x="-118" y="468" width="28" height="102" /><rect x="-86" y="490" width="26" height="80" /><rect x="-52" y="508" width="30" height="62" /></g>')
# Parc.1: two towers with red corner frames up top.
for x, top in ((-216, 360), (-170, 384)):
    west.append(f'<rect class="bl" x="{x}" y="{top}" width="34" height="{570 - top}" /><rect class="bc" x="{x}" y="{top}" width="11" height="{570 - top}" />'
                f'<rect class="col" x="{x + 30}" y="{top}" width="4" height="44" /><rect class="col" x="{x}" y="{top}" width="4" height="44" />')
    west.append('<g class="wl" stroke-width="2">' + ''.join(f'<line x1="{x + 14}" y1="{y}" x2="{x + 30}" y2="{y}" />' for y in range(top + 56, 560, 18)) + '</g>')
# 63 Building: gold glass, the top stepping down on the river side.
west.append('<path class="gold" d="M-330 570V424L-318 410H-298L-284 420V570Z" /><path class="goldh" d="M-330 570V424L-318 410H-314V570Z" />')
west.append('<g class="wl" stroke-width="2">' + ''.join(f'<line x1="-310" y1="{y}" x2="-288" y2="{y}" />' for y in range(432, 566, 14)) + '</g>')
# National Assembly: a wide low hall of square columns under a dome.
west.append('<ellipse class="dome" cx="-440" cy="526" rx="30" ry="24" /><rect class="bl" x="-476" y="524" width="72" height="6" />'
            '<rect class="bc" x="-488" y="530" width="96" height="40" /><rect class="bl" x="-494" y="528" width="108" height="5" />')
west.append('<g class="wl" stroke-width="3">' + ''.join(f'<line x1="{x}" y1="538" x2="{x}" y2="566" />' for x in range(-482, -394, 9)) + '</g>')
# East: Jamsil. Lotte World's Magic Island castle, low apartment slabs, the World Peace Gate at Olympic Park.
east = []
east.append('<rect class="wall" x="712" y="546" width="62" height="24" /><rect class="wall" x="708" y="530" width="13" height="40" /><rect class="wall" x="730" y="512" width="18" height="58" /><rect class="wall" x="760" y="526" width="14" height="44" />'
            '<path class="bl" d="M705 531L714.5 504L724 531Z" /><path class="bl" d="M727 513L739 474L751 513Z" /><path class="bl" d="M757 527L767 498L777 527Z" />'
            '<path class="bl" d="M733 570V556Q739 548 745 556V570Z" /><rect class="twr" x="738.5" y="464" width="1.5" height="11" />')
east.append('<g class="sky2"><rect x="788" y="514" width="34" height="56" /><rect x="1010" y="520" width="34" height="50" /><rect x="1150" y="508" width="30" height="62" /></g>'
            '<rect class="bl" x="826" y="530" width="30" height="40" /><rect class="bc" x="826" y="530" width="10" height="40" />'
            '<rect class="bl" x="1112" y="524" width="32" height="46" /><rect class="bc" x="1112" y="524" width="10" height="46" />')
east.append('<g class="wl" stroke-width="2"><line x1="840" y1="540" x2="852" y2="540" /><line x1="840" y1="552" x2="852" y2="552" /><line x1="1126" y1="534" x2="1140" y2="534" /><line x1="1126" y1="546" x2="1140" y2="546" /><line x1="1126" y1="558" x2="1140" y2="558" /></g>')
# World Peace Gate: a long winged roof on four great piers, its underside painted.
east.append('<g class="gate"><path d="M884 570L888 512H914L918 570Z" /><path d="M962 570L966 512H992L996 570Z" /></g>'
            '<path class="gate" d="M846 488Q872 504 900 504H980Q1008 504 1034 488Q1030 500 1016 510Q1000 516 980 516H900Q880 516 864 510Q850 500 846 488Z" />'
            '<path class="bl" d="M864 510Q880 516 900 516H980Q1000 516 1016 510L1012 514Q998 520 980 520H900Q882 520 868 514Z" opacity=".7" />'
            '<g class="twd"><rect x="896" y="526" width="6" height="2" /><rect x="974" y="526" width="6" height="2" /></g>')
svg = svg.replace('<rect class="wall" x="56" y="536"', '\n'.join(west + east) + '\n<rect class="wall" x="56" y="536"', 1)

# Mapo Bridge carries the board's bridge west; Jamsil Bridge crosses on the east.
svg = svg.replace('<rect class="bridge" x="0" y="560" width="300" height="8" /><g class="bridge">',
                  f'<rect class="bridge" x="{L}" y="560" width="{300 - L}" height="8" /><g class="bridge">'
                  + ''.join(f'<rect x="{x}" y="566" width="10" height="20" />' for x in range(-520, 0, 80)), 1)
jamsil = (f'<rect class="bridge" x="1036" y="562" width="{R - 1036}" height="7" /><g class="bridge">'
          + ''.join(f'<rect x="{x}" y="567" width="9" height="19" />' for x in range(1060, R, 70)) + '</g>')
trees_end = 'Q654 568 680 576V592H240Z" />'
svg = svg.replace(trees_end, trees_end + '\n' + jamsil + scallops(L, -10, seed=1) + scallops(680, R, seed=2), 1)

# The river, both ways: a sailboat off Yeouido, swan boats off Jamsil.
svg = svg.replace('<rect class="riv" x="0" y="586" width="680" height="100" />', f'<rect class="riv" x="{L}" y="586" width="{WW}" height="100" />', 1)
river = ('<rect class="rl" x="-500" y="608" width="130" height="4" rx="2" /><rect class="rl" x="-470" y="622" width="80" height="4" rx="2" />'
         '<rect class="rl" x="-200" y="652" width="140" height="3" rx="1.5" /><rect class="rl" x="760" y="612" width="110" height="3" rx="1.5" />'
         '<rect class="rl" x="1070" y="606" width="120" height="4" rx="2" /><rect class="rl" x="1100" y="620" width="70" height="4" rx="2" />'
         '<g transform="translate(-620 -10)"><path class="sail" d="M336 650L336 600L358 648Z" /><path class="sail" d="M332 650L332 614L316 648Z" /><path class="hull" d="M310 652H364L356 660H318Z" /><rect class="rl" x="300" y="664" width="80" height="3" rx="1.5" /></g>'
         + swan(900, 660) + swan(960, 650))
sailboat = '<path class="hull" d="M310 652H364L356 660H318Z" />'
svg = svg.replace(sailboat, sailboat + '\n' + river, 1)

# The ground both ways, its riverside path, and the props.
g1 = '<path class="g1" d="M0 680Q170 664 340 678T680 672V1400H0Z" />'
sides = (f'<path class="pth" d="M{L} 708Q-300 716 -60 708Q-30 707 -20 714Q-30 722 -60 722Q-300 730 {L} 722Z" />'
         f'<path class="pth" d="M{R} 704Q1040 712 800 704Q770 703 760 710Q770 718 800 718Q1040 726 {R} 718Z" />')
wide_g1 = f'<path class="g1" d="M{L} 678Q-270 692 0 680Q170 664 340 678T680 672Q950 662 {R} 678V1400H{L}Z" />'
# One ground across the whole width, so make-art.py finds it for the ground strip.
svg = svg.replace(g1, wide_g1 + '\n' + sides, 1)

props = []
# Patches of darker ground, like the board's.
for cx, cy, rx, ry in ((-400, 960, 160, 54), (-170, 1240, 170, 58), (-470, 1326, 150, 46), (1040, 1000, 160, 54), (1120, 1270, 170, 58), (860, 1326, 150, 46)):
    props.append(f'<g><ellipse class="g2" cx="{cx}" cy="{cy}" rx="{rx}" ry="{ry}" /><ellipse class="g3" cx="{cx - 20}" cy="{cy + 22}" rx="{int(rx * .6)}" ry="{int(ry * .6)}" /></g>')
# Yeouido's cherry-blossom road: a row along the riverside path, forsythia on the bank below it.
for i, x in enumerate(range(-500, -80, 68)):
    props.append(cherry(x, 708, 1.0 if i % 2 else .9, flip=i % 3 == 1))
for x, y, s in ((-460, 748, 1.0), (-330, 752, .9), (-200, 748, 1.0)):
    props.append(forsythia(x, y, s))
# Seokchon Lake by Lotte World: cherry trees around the water and a lakeside path.
props.append('<g><ellipse class="pth" cx="990" cy="866" rx="176" ry="54" /><ellipse class="riv" cx="990" cy="868" rx="158" ry="42" />'
             '<rect class="rl" x="920" y="858" width="110" height="4" rx="2" /><rect class="rl" x="950" y="874" width="70" height="3" rx="1.5" /></g>')
for i, x in enumerate((860, 930, 1050, 1120)):
    props.append(cherry(x, 826 + (i % 2) * 4, .78, flip=i % 2 == 1))
for i, x in enumerate((850, 1140)):
    props.append(cherry(x, 924 + i * 6, .9, flip=i == 1))
props.append(forsythia(800, 790, .9))
# Han River park: a rental bike, a picnic mat with a pop-up tent, benches, more blossom and forsythia.
props += [bike(860, 1060), picnic(1010, 1160), bench(900, 1300), bench(-300, 1100)]
props += [cherry(-440, 930), cherry(-150, 1020, .9, True), cherry(-480, 1200, 1.0, True), cherry(-200, 1370, .9),
          cherry(1160, 1060, .95), cherry(1150, 1360, 1.0, True), cherry(800, 1230, .9)]
props += [forsythia(-260, 860), forsythia(-380, 1290, .9), forsythia(1170, 1170, .9), forsythia(780, 960, .85), forsythia(-100, 1180, .8)]
svg = svg.replace('\n\n<ellipse class="sh" cx="345" cy="787"', '\n' + '\n'.join(props) + '\n\n<ellipse class="sh" cx="345" cy="787"', 1)

open(OUT, 'w').write(svg)
print('wrote', OUT)
