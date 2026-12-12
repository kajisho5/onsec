"""onsec ロゴ案（SVG）を作る。文字は書体から輪郭を取り出してパスにする（配布先に書体がなくても同じ形になる）。"""
import io, math, sys
from fontTools.ttLib import TTFont
from fontTools.varLib import instancer
from fontTools.pens.svgPathPen import SVGPathPen
from fontTools.pens.transformPen import TransformPen

NM = "/home/user/onsec/node_modules/@fontsource-variable/"
OUT = sys.argv[1]


def font(path, wght):
    f = TTFont(path)
    if "fvar" in f:
        f = instancer.instantiateVariableFont(f, {"wght": wght})
    return f


def text_path(f, s, size, x, y, tracking=0.0):
    """左下 (x, y) を基準に s をパスにする。戻り値は (d, 幅)"""
    gs = f.getGlyphSet()
    cmap = f.getBestCmap()
    upm = f["head"].unitsPerEm
    k = size / upm
    pen = SVGPathPen(gs)
    cx = 0.0
    for ch in s:
        g = cmap[ord(ch)]
        tp = TransformPen(pen, (k, 0, 0, -k, x + cx, y))
        gs[g].draw(tp)
        cx += gs[g].width * k + tracking * size
    return pen.getCommands(), cx - tracking * size


def r(v):
    return f"{v:.2f}".rstrip("0").rstrip(".")


def ticks(cx, cy, r_out, n, len_major, len_minor, w_major, w_minor, color, skip=()):
    out = []
    for i in range(n):
        if i in skip:
            continue
        a = math.radians(i * 360 / n)
        major = i % 5 == 0
        L = len_major if major else len_minor
        w = w_major if major else w_minor
        x1, y1 = cx + r_out * math.sin(a), cy - r_out * math.cos(a)
        x2, y2 = cx + (r_out - L) * math.sin(a), cy - (r_out - L) * math.cos(a)
        out.append(f'<line x1="{r(x1)}" y1="{r(y1)}" x2="{r(x2)}" y2="{r(y2)}" stroke-width="{r(w)}"/>')
    return f'<g stroke="{color}" stroke-linecap="butt">' + "".join(out) + "</g>"


def svg(body, w=1024, h=1024, title="onsec"):
    return f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {w} {h}" role="img" aria-label="{title}"><title>{title}</title>{body}</svg>\n'


def save(name, s):
    open(f"{OUT}/{name}.svg", "w").write(s)


# ---------- A 00秒の針：紙の地に 60 本の目盛り。12 時の1本だけが長い橙の針になる
PAPER, INK, SIGNAL = "#ECEAE4", "#141517", "#FF4A1C"


def mark_a(cx, cy, R):
    t = ticks(cx, cy, R, 60, R * 0.2, R * 0.09, R * 0.06, R * 0.022, INK, skip=(0,))
    hand = f'<rect x="{r(cx - R * 0.03)}" y="{r(cy - R)}" width="{r(R * 0.06)}" height="{r(R)}" fill="{SIGNAL}"/>'
    hub = f'<circle cx="{r(cx)}" cy="{r(cy)}" r="{r(R * 0.075)}" fill="{SIGNAL}"/>'
    return t + hand + hub


save("a-icon", svg(f'<rect width="1024" height="1024" fill="{PAPER}"/>' + mark_a(512, 512, 372)))

# ---------- B 1秒の切り欠き：太い輪から 12 時の 1 秒ぶん（6 度）だけを抜き、そこに光る点
GRAPH_TOP, GRAPH_BOT, WHITE, AMBER = "#2B2E33", "#16181B", "#F2F1EE", "#FFB020"


def ring_gap(cx, cy, R_out, R_in, gap_deg):
    g = math.radians(gap_deg / 2)
    def p(R, a):
        return cx + R * math.sin(a), cy - R * math.cos(a)
    o1, o2 = p(R_out, g), p(R_out, -g)
    i1, i2 = p(R_in, -g), p(R_in, g)
    return (f'M{r(o1[0])} {r(o1[1])}A{r(R_out)} {r(R_out)} 0 1 1 {r(o2[0])} {r(o2[1])}'
            f'L{r(i1[0])} {r(i1[1])}A{r(R_in)} {r(R_in)} 0 1 0 {r(i2[0])} {r(i2[1])}Z')


def mark_b(cx, cy, R, white=WHITE, inner=0.64):
    d = ring_gap(cx, cy, R, R * inner, 16)
    dot = f'<circle cx="{r(cx)}" cy="{r(cy - R * (1 + inner) / 2)}" r="{r(R * (1 - inner) * 0.28)}" fill="{AMBER}"/>'
    return f'<path d="{d}" fill="{white}"/>' + dot


bg_b = (f'<defs><linearGradient id="g" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="{GRAPH_TOP}"/>'
        f'<stop offset="1" stop-color="{GRAPH_BOT}"/></linearGradient></defs><rect width="1024" height="1024" fill="url(#g)"/>')
save("b-icon", svg(bg_b + mark_b(512, 512, 330)))

# ---------- C 点滅するコロン：時計の「:」。上の点だけが今の秒で光る
ORANGE, DEEP = "#FF5A1F", "#1A0E09"


def mark_c(cx, cy, s, top=DEEP, bottom=DEEP, glow=None):
    # 角の丸い正方形の点を2つ。上の点は少し前に出す（光る点）
    a = s
    gap = s * 0.62
    y1, y2 = cy - gap / 2 - a, cy + gap / 2
    rx = a * 0.18
    top_dot = f'<rect x="{r(cx - a / 2)}" y="{r(y1)}" width="{r(a)}" height="{r(a)}" rx="{r(rx)}" fill="{top}"/>'
    bot_dot = f'<rect x="{r(cx - a / 2)}" y="{r(y2)}" width="{r(a)}" height="{r(a)}" rx="{r(rx)}" fill="{bottom}"/>'
    return top_dot + bot_dot


save("c-icon", svg(f'<rect width="1024" height="1024" fill="{ORANGE}"/>' + mark_c(512, 512, 250, top="#FFF4EC", bottom=DEEP)))

# ---------- 文字と組み合わせた横長のロゴ（ワードマーク）
sg = font(NM + "space-grotesk/files/space-grotesk-latin-wght-normal.woff2", 600)
ub = font(NM + "unbounded/files/unbounded-latin-wght-normal.woff2", 600)
it = font(NM + "inter/files/inter-latin-wght-normal.woff2", 700)

# A：記号 + onsec（Space Grotesk）
d, w = text_path(sg, "onsec", 200, 300, 330, tracking=-0.02)
save("a-wordmark", svg(f'<rect width="1400" height="480" fill="{PAPER}"/>' + mark_a(170, 240, 120) + f'<path d="{d}" fill="{INK}"/>', 1400, 480))
# B：o を記号に置き換える（Unbounded）
d, w = text_path(ub, "nsec", 190, 300, 320, tracking=-0.01)
save("b-wordmark", svg(bg_b.replace('width="1024" height="1024"', 'width="1400" height="480"') + mark_b(222, 265, 60, inner=0.46) + f'<path d="{d}" fill="{WHITE}"/>', 1400, 480))
# C：on:sec のコロンを記号にする（Inter）
d1, w1 = text_path(it, "on", 210, 160, 320, tracking=-0.03)
d2, w2 = text_path(it, "sec", 210, 160 + w1 + 150, 320, tracking=-0.03)
save("c-wordmark", svg(f'<rect width="1400" height="480" fill="{ORANGE}"/>' + f'<path d="{d1} {d2}" fill="{DEEP}"/>' + mark_c(160 + w1 + 75, 262, 52, top="#FFF4EC", bottom=DEEP), 1400, 480))
print("ok")
