"""Generates the game's 2D vector illustrations (icons, character avatars, logo) as SVG into art_src/.
Style: layered gradient fills, a dark outline, a soft highlight and a ground shadow. Run, then
`godot --path . -- --render-art` rasterises them to assets/art2d/*.png."""
import os

OUT = "#0e1320"
HERE = os.path.dirname(os.path.abspath(__file__))
DST = os.path.join(os.path.dirname(HERE), "art_src")
os.makedirs(DST, exist_ok=True)

PAL = {
    "gold": ("#ffe27a", "#f0a010"), "blue": ("#7cc4ff", "#2468dc"), "red": ("#ff8a78", "#c92f28"),
    "green": ("#7df0ae", "#1f9d5c"), "white": ("#ffffff", "#b4c0d4"), "dark": ("#59647c", "#232b3c"),
    "orange": ("#ffc065", "#ee7410"), "sky": ("#bfe4ff", "#6fb3f2"), "cloud": ("#ffffff", "#c3d3ea"),
    "grey": ("#d7dde8", "#8a95aa"), "navy": ("#26324f", "#0b1020"), "yellow": ("#fff08a", "#f5b800"),
    "purple": ("#d3b8ff", "#7a4fe0"),
}


def defs():
    out = ""
    for k, (a, b) in PAL.items():
        out += f'<linearGradient id="{k}" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="{a}"/><stop offset="1" stop-color="{b}"/></linearGradient>'
        out += f'<linearGradient id="{k}h" x1="0" y1="0" x2="1" y2="0"><stop offset="0" stop-color="{a}"/><stop offset="1" stop-color="{b}"/></linearGradient>'
    return out


def svg(body, size=128, extra=""):
    return f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {size} {size}"><defs>{defs()}{extra}</defs>{body}</svg>'


def shadow(cx=64, cy=117, rx=40, ry=6):
    return f'<ellipse cx="{cx}" cy="{cy}" rx="{rx}" ry="{ry}" fill="#000" opacity="0.28"/>'


def shape(d, fill, w=3.2, extra=""):
    return f'<path d="{d}" fill="url(#{fill})" stroke="{OUT}" stroke-width="{w}" stroke-linejoin="round" stroke-linecap="round" {extra}/>'


def solid(d, fill, w=3.2, extra=""):
    return f'<path d="{d}" fill="{fill}" stroke="{OUT}" stroke-width="{w}" stroke-linejoin="round" stroke-linecap="round" {extra}/>'


def shine(d, op=0.45):
    return f'<path d="{d}" fill="#fff" opacity="{op}"/>'


def circ(cx, cy, r, fill, w=3.2, grad=True):
    f = f"url(#{fill})" if grad else fill
    return f'<circle cx="{cx}" cy="{cy}" r="{r}" fill="{f}" stroke="{OUT}" stroke-width="{w}"/>'


def rrect(x, y, w, h, r, fill, sw=3.2, grad=True):
    f = f"url(#{fill})" if grad else fill
    return f'<rect x="{x}" y="{y}" width="{w}" height="{h}" rx="{r}" fill="{f}" stroke="{OUT}" stroke-width="{sw}"/>'


# ----------------------------------------------------------------- aircraft
PLANE = "M64 8 C71 8 74 20 74 34 L74 58 L116 82 L116 94 L74 82 L73 102 L86 112 L86 120 L64 115 L42 120 L42 112 L55 102 L54 82 L12 94 L12 82 L54 58 L54 34 C54 20 57 8 64 8 Z"


def plane(cx=64, cy=64, s=1.0, rot=0, tail="gold", extra_shadow=False):
    g = f'<g transform="translate({cx} {cy}) rotate({rot}) scale({s}) translate(-64 -64)">'
    g += shape(PLANE, "white", 3.6)
    g += shine("M64 12 C58 12 57 22 57 34 L57 62 L18 84 L18 88 L57 70 Z", 0.55)
    g += solid("M54 96 L64 92 L74 96 L76 110 L64 107 L52 110 Z", PAL[tail][1] if tail in PAL else tail, 3)
    g += rrect(33, 82, 11, 20, 5, "dark", 2.6) + rrect(84, 82, 11, 20, 5, "dark", 2.6)
    g += solid("M60 20 Q64 15 68 20 L67 27 Q64 24 61 27 Z", "#17263f", 2.2)
    g += '</g>'
    return g


def runway(y=86):
    body = f'<path d="M8 {y} L120 {y} L106 118 L22 118 Z" fill="url(#dark)" stroke="{OUT}" stroke-width="3.2" stroke-linejoin="round"/>'
    for i in range(4):
        x1 = 28 + i * 18
        body += f'<path d="M{64 + (x1 - 64) * 0.9} {y + 8} l5 0 l2 10 l-6 0 Z" fill="#f4f6fa" opacity="0.95"/>'
    return body


ICONS = {}
ICONS["plane"] = svg(shadow(64, 118, 34, 5) + plane(64, 62, 0.92, 38))
ICONS["land"] = svg(runway(88) + plane(70, 52, 0.62, 118) + shadow(64, 119, 44, 4))
ICONS["takeoff"] = svg(runway(88) + plane(66, 48, 0.62, 28) + shadow(64, 119, 44, 4))
ICONS["taxi"] = svg(runway(82) + f'<path d="M20 106 Q64 84 108 100" stroke="#ffd23a" stroke-width="4" stroke-dasharray="9 7" fill="none" stroke-linecap="round"/>' + plane(66, 66, 0.55, 80))

# ----------------------------------------------------------------- vehicles (side view)
def wheel(cx, cy, r=11):
    return circ(cx, cy, r, "#1a2030", 3, False) + circ(cx, cy, r * 0.45, "grey", 2)


ICONS["bus"] = svg(shadow(64, 108, 52, 5)
    + shape("M10 52 Q10 36 26 36 L108 36 Q120 36 120 50 L120 88 L10 88 Z", "yellow")
    + shine("M16 52 Q16 41 28 41 L104 41 Q112 41 114 46 L114 50 L16 50 Z", 0.5)
    + rrect(20, 48, 78, 22, 4, "#17263f", 2.6, False) + f'<path d="M58 48 V70 M78 48 V70" stroke="{OUT}" stroke-width="2.6"/>'
    + f'<path d="M24 52 L50 52 L44 60 L24 60 Z" fill="#fff" opacity="0.28"/>'
    + rrect(102, 48, 14, 24, 3, "#17263f", 2.6, False) + rrect(104, 78, 12, 6, 2, "#fff6c2", 2, False)
    + f'<path d="M10 78 H120" stroke="{OUT}" stroke-width="2.4" opacity="0.5"/>'
    + wheel(36, 90) + wheel(92, 90))

ICONS["bag"] = svg(shadow(64, 108, 54, 5)
    + rrect(8, 74, 52, 8, 3, "grey", 2.6) + rrect(64, 74, 36, 8, 3, "grey", 2.6)
    + rrect(14, 52, 18, 22, 3, "blue", 2.6) + rrect(34, 58, 20, 16, 3, "red", 2.6) + rrect(70, 54, 22, 20, 3, "green", 2.6)
    + shape("M96 60 L110 60 L118 76 L118 90 L96 90 Z", "orange") + rrect(98, 64, 10, 10, 2, "#17263f", 2.2, False)
    + wheel(22, 90, 8) + wheel(50, 90, 8) + wheel(80, 90, 8) + wheel(106, 92, 10)
    + f'<path d="M60 78 H64 M100 78 H96" stroke="{OUT}" stroke-width="3" stroke-linecap="round"/>')

ICONS["fuel"] = svg(shadow(64, 108, 54, 5)
    + rrect(10, 40, 72, 40, 20, "red")
    + shine("M24 46 H70 Q74 46 74 50 H20 Q20 46 24 46 Z", 0.5)
    + rrect(40, 34, 14, 8, 3, "yellow", 2.4)
    + shape("M82 56 L100 56 L116 72 L116 86 L82 86 Z", "white") + rrect(90, 60, 14, 14, 2, "#17263f", 2.2, False)
    + rrect(8, 82, 76, 6, 2, "dark", 2.4)
    + wheel(26, 92, 10) + wheel(52, 92, 10) + wheel(98, 92, 10)
    + f'<path d="M30 60 H62" stroke="#fff" stroke-width="5" stroke-linecap="round" opacity="0.8"/>')

ICONS["tug"] = svg(shadow(64, 108, 48, 5)
    + rrect(26, 68, 80, 20, 7, "blue") + shape("M44 68 L50 46 L88 46 L96 68 Z", "white")
    + rrect(54, 51, 28, 14, 3, "#17263f", 2.4, False) + shine("M48 66 L53 50 L72 50 L68 66 Z", 0.35)
    + f'<path d="M26 80 H8" stroke="{OUT}" stroke-width="5" stroke-linecap="round"/>' + circ(8, 80, 4, "grey", 2.4)
    + circ(70, 42, 5, "gold", 2.4) + wheel(44, 92, 11) + wheel(88, 92, 11))

# ----------------------------------------------------------------- symbols
ICONS["stand"] = svg(shadow(64, 118, 30, 5)
    + shape("M64 8 C86 8 100 24 100 44 C100 70 64 112 64 112 C64 112 28 70 28 44 C28 24 42 8 64 8 Z", "blue")
    + shine("M44 24 C52 14 70 12 80 18 C68 18 54 26 48 42 C40 40 38 30 44 24 Z", 0.5)
    + circ(64, 44, 19, "white", 3) + plane(64, 44, 0.18, 0, "gold"))

ICONS["star"] = svg(shadow(64, 118, 36, 5)
    + shape("M64 8 L79 44 L118 48 L88 74 L98 112 L64 92 L30 112 L40 74 L10 48 L49 44 Z", "gold", 3.6)
    + shine("M64 16 L76 44 L64 52 L52 44 Z", 0.5) + f'<path d="M64 52 L88 74 L98 112 L64 92 Z" fill="#c07400" opacity="0.28"/>')

CLOUD = "M34 92 C18 92 12 78 22 68 C20 52 38 44 50 54 C54 34 82 30 92 48 C110 46 120 66 108 78 C112 88 104 94 94 92 Z"


def cloud(fill="cloud", dy=0):
    return f'<g transform="translate(0 {dy})">' + shape(CLOUD, fill, 3.4) + shine("M30 74 C26 62 36 54 46 60 C52 42 72 40 82 50 C60 48 44 56 34 74 Z", 0.6) + '</g>'


def drop(x, y):
    return shape(f"M{x} {y} C{x - 8} {y + 12} {x - 7} {y + 20} {x} {y + 20} C{x + 7} {y + 20} {x + 8} {y + 12} {x} {y} Z", "blue", 2.6)


ICONS["rain"] = svg(cloud("cloud", -8) + drop(38, 86) + drop(64, 94) + drop(90, 86))
ICONS["fog"] = svg(cloud("grey", -12)
    + rrect(14, 84, 70, 9, 4.5, "white", 2.6) + rrect(36, 98, 78, 9, 4.5, "white", 2.6) + rrect(18, 112, 62, 8, 4, "grey", 2.4))

rays = "".join(f'<path d="M64 8 L70 26 L58 26 Z" transform="rotate({i * 45} 64 64)" fill="url(#gold)" stroke="{OUT}" stroke-width="2.6" stroke-linejoin="round"/>' for i in range(8))
ICONS["sun"] = svg(rays + circ(64, 64, 28, "yellow", 3.6) + shine("M46 52 C50 42 62 38 72 40 C60 44 52 52 50 62 C44 62 42 56 46 52 Z", 0.6))

ICONS["moon"] = svg(shadow(64, 118, 30, 5)
    + shape("M82 12 C54 14 34 38 38 66 C42 94 70 112 98 104 C78 100 62 82 64 60 C66 40 76 24 82 12 Z", "yellow", 3.6)
    + shine("M70 22 C54 30 46 46 48 60 C54 44 62 32 74 24 Z", 0.6)
    + f'<circle cx="96" cy="36" r="4" fill="#ffe27a" stroke="{OUT}" stroke-width="2"/><circle cx="108" cy="56" r="2.6" fill="#ffe27a" stroke="{OUT}" stroke-width="1.6"/>')

ICONS["wind"] = svg(
    f'<path d="M12 50 H78 C96 50 100 28 84 26 C74 25 70 34 74 40" fill="none" stroke="{OUT}" stroke-width="15" stroke-linecap="round"/>'
    f'<path d="M12 50 H78 C96 50 100 28 84 26 C74 25 70 34 74 40" fill="none" stroke="url(#sky)" stroke-width="9" stroke-linecap="round"/>'
    f'<path d="M20 74 H100 C122 74 124 98 106 100 C96 101 92 92 96 86" fill="none" stroke="{OUT}" stroke-width="15" stroke-linecap="round"/>'
    f'<path d="M20 74 H100 C122 74 124 98 106 100 C96 101 92 92 96 86" fill="none" stroke="url(#white)" stroke-width="9" stroke-linecap="round"/>'
    f'<path d="M12 98 H58" fill="none" stroke="{OUT}" stroke-width="15" stroke-linecap="round"/><path d="M12 98 H58" fill="none" stroke="url(#sky)" stroke-width="9" stroke-linecap="round"/>')

ICONS["warn"] = svg(shadow(64, 118, 38, 5)
    + shape("M64 10 L118 104 L10 104 Z", "orange", 4, 'stroke-linejoin="round"')
    + shine("M64 20 L40 62 L58 62 Z", 0.4)
    + f'<path d="M64 40 V76" stroke="{OUT}" stroke-width="10" stroke-linecap="round"/><circle cx="64" cy="90" r="6" fill="{OUT}"/>')

ICONS["check"] = svg(shadow(64, 118, 38, 5) + circ(64, 62, 48, "green", 3.8)
    + shine("M30 46 C38 24 66 14 90 22 C64 24 44 36 36 58 C30 56 28 52 30 46 Z", 0.5)
    + f'<path d="M38 64 L56 82 L92 44" fill="none" stroke="{OUT}" stroke-width="17" stroke-linecap="round" stroke-linejoin="round"/><path d="M38 64 L56 82 L92 44" fill="none" stroke="#fff" stroke-width="10" stroke-linecap="round" stroke-linejoin="round"/>')

ICONS["lock"] = svg(shadow(64, 118, 34, 5)
    + f'<path d="M38 56 V40 C38 22 90 22 90 40 V56" fill="none" stroke="{OUT}" stroke-width="16" stroke-linecap="round"/><path d="M38 56 V40 C38 22 90 22 90 40 V56" fill="none" stroke="url(#grey)" stroke-width="9" stroke-linecap="round"/>'
    + rrect(24, 54, 80, 58, 12, "gold", 3.6) + shine("M32 64 H96 Q98 64 98 68 H30 Q30 64 32 64 Z", 0.5)
    + f'<circle cx="64" cy="80" r="8" fill="{OUT}"/><path d="M60 84 H68 L70 100 H58 Z" fill="{OUT}"/>')

ticks = "".join(f'<path d="M64 20 V28" transform="rotate({i * 30} 64 64)" stroke="{OUT}" stroke-width="{4 if i % 3 == 0 else 2.4}" stroke-linecap="round"/>' for i in range(12))
ICONS["clock"] = svg(shadow(64, 118, 36, 5) + circ(64, 62, 50, "gold", 3.8) + circ(64, 62, 40, "#fbfcff", 3, False) + shine("M32 46 C40 28 62 20 82 26 C60 28 44 38 36 56 Z", 0.5) + ticks
    + f'<path d="M64 62 V36" stroke="{OUT}" stroke-width="6" stroke-linecap="round"/><path d="M64 62 L82 74" stroke="#d6322b" stroke-width="5" stroke-linecap="round"/><circle cx="64" cy="62" r="5" fill="{OUT}"/>')

ICONS["bird"] = svg(shadow(64, 114, 30, 4)
    + shape("M8 58 C26 28 50 32 62 60 L66 60 C78 32 102 28 120 58 C100 50 84 58 70 84 L58 84 C44 58 28 50 8 58 Z", "white", 3.6)
    + shine("M12 56 C28 36 46 40 58 58 C46 48 30 48 16 60 Z", 0.6)
    + shape("M54 62 C54 52 74 52 74 62 L72 92 C70 100 58 100 56 92 Z", "white", 3.2)
    + circ(64, 52, 9, "white", 3) + solid("M71 50 L84 54 L71 58 Z", "#ffb21a", 2.4) + f'<circle cx="66" cy="49" r="2.4" fill="{OUT}"/>')

ICONS["radar"] = svg(shadow(64, 119, 38, 5)
    + circ(64, 62, 50, "gold", 4) + circ(64, 62, 41, "navy", 3, True)
    + f'<circle cx="64" cy="62" r="28" fill="none" stroke="#35c47c" stroke-opacity="0.55" stroke-width="2.4"/><circle cx="64" cy="62" r="14" fill="none" stroke="#35c47c" stroke-opacity="0.55" stroke-width="2.4"/>'
    + f'<path d="M64 21 V103 M23 62 H105" stroke="#35c47c" stroke-opacity="0.4" stroke-width="2"/>'
    + '<path d="M64 62 L64 22 A40 40 0 0 1 98 40 Z" fill="#35c47c" opacity="0.55"/>'
    + f'<path d="M64 62 L64 22" stroke="#9dffc9" stroke-width="3" stroke-linecap="round"/>'
    + f'<circle cx="86" cy="44" r="4.4" fill="#ff5a3a" stroke="{OUT}" stroke-width="1.8"/><circle cx="46" cy="78" r="3.4" fill="#ffd23a" stroke="{OUT}" stroke-width="1.6"/>'
    + shine("M26 48 C32 30 50 20 68 20 C50 26 38 36 32 54 Z", 0.28))

ICONS["arrow"] = svg(shadow(64, 112, 40, 4)
    + shape("M12 48 H70 V26 L118 64 L70 102 V80 H12 Z", "gold", 4) + shine("M16 52 H74 V32 L100 52 H20 Z", 0.5))

ICONS["shield"] = svg(shadow(64, 119, 32, 4)
    + shape("M64 8 L112 24 V60 C112 88 90 108 64 118 C38 108 16 88 16 60 V24 Z", "blue", 4)
    + shine("M64 14 L26 28 V52 C34 40 50 30 64 28 Z", 0.5)
    + f'<path d="M40 62 L58 80 L90 42" fill="none" stroke="{OUT}" stroke-width="15" stroke-linecap="round" stroke-linejoin="round"/><path d="M40 62 L58 80 L90 42" fill="none" stroke="#fff" stroke-width="8" stroke-linecap="round" stroke-linejoin="round"/>')

ICONS["storm"] = svg(shadow(64, 119, 26, 4)
    + shape("M78 6 L26 70 H56 L44 122 L102 52 H70 Z", "yellow", 4) + shine("M76 14 L40 62 H62 Z", 0.5))

gear_pts = []
import math
for i in range(16):
    a = i * math.pi / 8
    r = 52 if i % 2 == 0 else 40
    for da in (-0.1, 0.1):
        gear_pts.append((64 + r * math.cos(a + da), 64 + r * math.sin(a + da)))
GEAR = "M" + " L".join(f"{x:.1f} {y:.1f}" for x, y in gear_pts) + " Z"
ICONS["gear"] = svg(shadow(64, 119, 36, 4) + shape(GEAR, "grey", 3.6) + circ(64, 64, 20, "#232b3c", 3.2, False) + shine("M30 42 C38 24 58 16 78 20 C56 24 42 34 36 52 Z", 0.5))


# ----------------------------------------------------------------- character avatars
SKIN = [("#f7d3b0", "#e3ab82"), ("#e8b88c", "#c98e61"), ("#c98a5c", "#a4673d"), ("#9a6240", "#7a4528"), ("#6e432b", "#53301d")]
HAIR = ["#1d1511", "#3b2a1b", "#0f0f12", "#5f3d1f", "#2b1c12"]
SUIT = ["#ffb400", "#38bdf8", "#35c47c", "#f43f5e", "#b48cff", "#ff8a1f"]


def shade_hex(c, f):
    c = c.lstrip("#")
    r, g, b = int(c[0:2], 16), int(c[2:4], 16), int(c[4:6], 16)
    return "#%02x%02x%02x" % (max(0, min(255, int(r * f))), max(0, min(255, int(g * f))), max(0, min(255, int(b * f))))


def avatar(suit, skin_i):
    s1, s2 = SKIN[skin_i]
    hair = HAIR[skin_i]
    sl, sd = shade_hex(suit, 1.15), shade_hex(suit, 0.62)
    hexpts = " ".join(f"{80 + 76 * math.cos(math.pi / 6 + i * math.pi / 3):.1f},{80 + 76 * math.sin(math.pi / 6 + i * math.pi / 3):.1f}" for i in range(6))
    hexin = " ".join(f"{80 + 68 * math.cos(math.pi / 6 + i * math.pi / 3):.1f},{80 + 68 * math.sin(math.pi / 6 + i * math.pi / 3):.1f}" for i in range(6))
    ex = f'''<linearGradient id="skin" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="{s1}"/><stop offset="1" stop-color="{s2}"/></linearGradient>
<linearGradient id="suit" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="{sl}"/><stop offset="1" stop-color="{sd}"/></linearGradient>
<linearGradient id="rim" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#ffe9a0"/><stop offset="0.5" stop-color="#ffb400"/><stop offset="1" stop-color="#a86800"/></linearGradient>
<radialGradient id="bgl" cx="0.5" cy="0.35" r="0.8"><stop offset="0" stop-color="{suit}" stop-opacity="0.55"/><stop offset="1" stop-color="#0b1020" stop-opacity="1"/></radialGradient>'''
    body = f'<polygon points="{hexpts}" fill="url(#rim)" stroke="{OUT}" stroke-width="3" stroke-linejoin="round"/>'
    body += f'<polygon points="{hexin}" fill="url(#bgl)" stroke="{OUT}" stroke-width="2" stroke-linejoin="round"/>'
    body += f'<path d="M26 148 C26 118 48 108 80 108 C112 108 134 118 134 148 L126 150 C100 156 60 156 34 150 Z" fill="url(#suit)" stroke="{OUT}" stroke-width="3.4" stroke-linejoin="round"/>'
    body += f'<path d="M30 140 C34 124 50 116 66 114 L60 148 Z" fill="#fff" opacity="0.16"/>'
    body += f'<path d="M64 108 L80 134 L96 108 Z" fill="#fff" stroke="{OUT}" stroke-width="2.6" stroke-linejoin="round"/>'
    body += f'<path d="M80 134 L72 150 H88 Z" fill="{sd}" stroke="{OUT}" stroke-width="2.4" stroke-linejoin="round"/>'
    body += f'<rect x="70" y="92" width="20" height="22" rx="6" fill="url(#skin)" stroke="{OUT}" stroke-width="3"/>'
    body += f'<ellipse cx="49" cy="72" rx="6.5" ry="9" fill="url(#skin)" stroke="{OUT}" stroke-width="2.8"/><ellipse cx="111" cy="72" rx="6.5" ry="9" fill="url(#skin)" stroke="{OUT}" stroke-width="2.8"/>'
    body += f'<ellipse cx="80" cy="68" rx="31" ry="37" fill="url(#skin)" stroke="{OUT}" stroke-width="3.4"/>'
    body += f'<path d="M48 64 C44 36 62 22 80 22 C100 22 116 36 112 64 C108 50 98 42 80 42 C62 42 52 50 48 64 Z" fill="{hair}" stroke="{OUT}" stroke-width="3" stroke-linejoin="round"/>'
    body += f'<path d="M62 30 C70 26 80 26 88 28" stroke="#fff" stroke-width="3" opacity="0.3" fill="none" stroke-linecap="round"/>'
    for ex_ in (67, 93):
        body += f'<ellipse cx="{ex_}" cy="70" rx="5.6" ry="6.4" fill="#fff" stroke="{OUT}" stroke-width="2"/><circle cx="{ex_}" cy="71" r="3.4" fill="#1a1018"/><circle cx="{ex_ + 1.2}" cy="69.4" r="1.2" fill="#fff"/>'
        body += f'<path d="M{ex_ - 7} 60 Q{ex_} 55 {ex_ + 7} 60" stroke="{hair}" stroke-width="3.4" fill="none" stroke-linecap="round"/>'
    body += f'<path d="M80 74 C77 80 76 84 80 85 C83 85 84 82 82 80" fill="none" stroke="#000" stroke-opacity="0.35" stroke-width="2.2" stroke-linecap="round"/>'
    body += f'<path d="M68 92 Q80 100 92 92" fill="none" stroke="#7a2e2e" stroke-width="3.2" stroke-linecap="round"/>'
    body += f'<path d="M45 70 C42 28 118 28 115 70" fill="none" stroke="{OUT}" stroke-width="9" stroke-linecap="round"/><path d="M45 70 C42 28 118 28 115 70" fill="none" stroke="#3a4560" stroke-width="5" stroke-linecap="round"/>'
    for cx in (41, 119):
        body += f'<rect x="{cx - 8}" y="62" width="16" height="26" rx="7" fill="#242d42" stroke="{OUT}" stroke-width="3"/><rect x="{cx - 4}" y="68" width="8" height="14" rx="4" fill="{suit}" stroke="{OUT}" stroke-width="1.8"/>'
    body += f'<path d="M42 88 C40 104 58 106 68 98" fill="none" stroke="{OUT}" stroke-width="6" stroke-linecap="round"/><path d="M42 88 C40 104 58 106 68 98" fill="none" stroke="#3a4560" stroke-width="2.6" stroke-linecap="round"/><circle cx="70" cy="97" r="5" fill="#161c2c" stroke="{OUT}" stroke-width="2"/>'
    return svg(body, 160, ex)


AVATARS = {f"avatar_c{c}_s{s}": avatar(SUIT[c], s) for c in range(6) for s in range(5)}


# ----------------------------------------------------------------- game logo
def logo():
    hexpts = lambda r: " ".join(f"{128 + r * math.cos(math.pi / 6 + i * math.pi / 3):.1f},{128 + r * math.sin(math.pi / 6 + i * math.pi / 3):.1f}" for i in range(6))
    ex = '''<linearGradient id="rim" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#fff0b0"/><stop offset="0.45" stop-color="#ffb400"/><stop offset="1" stop-color="#9a5e00"/></linearGradient>
<linearGradient id="face" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#2a3a66"/><stop offset="1" stop-color="#0a1022"/></linearGradient>
<radialGradient id="glow" cx="0.5" cy="0.3" r="0.8"><stop offset="0" stop-color="#ffb400" stop-opacity="0.4"/><stop offset="1" stop-color="#ffb400" stop-opacity="0"/></radialGradient>'''
    body = f'<polygon points="{hexpts(120)}" fill="url(#rim)" stroke="{OUT}" stroke-width="5" stroke-linejoin="round"/>'
    body += f'<polygon points="{hexpts(104)}" fill="#0b1020" stroke="{OUT}" stroke-width="3" stroke-linejoin="round"/>'
    body += f'<polygon points="{hexpts(96)}" fill="url(#face)" stroke="#ffb400" stroke-opacity="0.5" stroke-width="2" stroke-linejoin="round"/>'
    body += f'<polygon points="{hexpts(96)}" fill="url(#glow)"/>'
    body += f'<g transform="rotate(-32 128 128)">'
    for dy in (-46, 46):
        body += f'<rect x="52" y="{128 + dy - 12}" width="152" height="24" rx="3" fill="#3a4258" stroke="{OUT}" stroke-width="3"/>'
        for i in range(6):
            body += f'<rect x="{62 + i * 24}" y="{128 + dy - 2}" width="13" height="4" rx="2" fill="#f1f4fa"/>'
    body += '</g>'
    body += f'<g transform="translate(128 128) rotate(58) scale(1.35) translate(-64 -64)" opacity="0.32"><path d="{PLANE}" fill="#000" transform="translate(6 7)"/></g>'
    body += plane(128, 128, 1.35, 58, "gold")
    return svg(body, 256, ex)


# ----------------------------------------------------------------- flat variants (solid fills, no outlines or highlights)
import re


def _mix(a, b):
    a, b = a.lstrip("#"), b.lstrip("#")
    return "#" + "".join("%02x" % ((int(a[i:i + 2], 16) + int(b[i:i + 2], 16)) // 2) for i in (0, 2, 4))


def flatten(svg_text):
    grads = {}
    for m in re.finditer(r'<(linear|radial)Gradient id="([^"]+)"[^>]*>(.*?)</(?:linear|radial)Gradient>', svg_text, re.S):
        stops = re.findall(r'stop-color="(#[0-9a-fA-F]{6})"', m.group(3))
        if stops:
            grads[m.group(2)] = stops[0] if len(stops) == 1 else _mix(stops[0], stops[-1])
    out = re.sub(r'url\(#([^)]+)\)', lambda m: grads.get(m.group(1), "#888888"), svg_text)
    # drop outline underlays (thick dark stroke with no fill), ground shadows and highlight shapes
    out = re.sub(r'<path [^>]*fill="none"[^>]*stroke="%s"[^>]*stroke-width="(?:9|1[0-9])(?:\.\d+)?"[^>]*/>' % OUT, "", out)
    out = re.sub(r'<ellipse [^>]*fill="#000"[^>]*opacity="0\.28"[^>]*/>', "", out)
    out = re.sub(r'<path [^>]*fill="#fff"[^>]*opacity="0\.[0-9]+"[^>]*/>', "", out)
    # strip outlines from filled shapes only (line work such as clock hands keeps its stroke)
    def unstroke(m):
        tag = m.group(0)
        if 'stroke="%s"' % OUT in tag and 'fill="none"' not in tag and ' fill="' in tag:
            tag = tag.replace('stroke="%s"' % OUT, 'stroke="none"')
        return tag
    out = re.sub(r'<(?:path|circle|rect|ellipse|polygon)[^>]*>', unstroke, out)
    return out


# ----------------------------------------------------------------- write
count = 0
for name, content in ICONS.items():
    open(os.path.join(DST, f"flat_icon_{name}.svg"), "w", encoding="utf-8").write(flatten(content))
    count += 1
for name, content in AVATARS.items():
    open(os.path.join(DST, f"flat_{name}.svg"), "w", encoding="utf-8").write(flatten(content))
    count += 1
lg = logo()
open(os.path.join(DST, "flat_logo_game.svg"), "w", encoding="utf-8").write(flatten(lg))
count += 1
print("wrote", count, "svg files to", DST)
