# アイコンの案（D・E・F）を SVG で書き出し、大きさ違いと並べた見本 index.html を作る
import math
from fontTools.ttLib import TTFont
from fontTools.varLib.instancer import instantiateVariableFont
from fontTools.pens.svgPathPen import SVGPathPen
from fontTools.pens.transformPen import TransformPen
import sys

def svg(body): return f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1024 1024" role="img" aria-label="onsec"><title>onsec</title>{body}</svg>'
n = lambda v: f'{v:.1f}'.rstrip('0').rstrip('.')

# D：スタジオの輪。12 個の点と、真ん中に「:」
dots = ''
for i in range(12):
    a = math.radians(i * 30 - 90); R = 336
    lit = i <= 8
    dots += f'<circle cx="{n(512+R*math.cos(a))}" cy="{n(512+R*math.sin(a))}" r="68" fill="{"#FFF4EC" if lit else "#C93D0B"}"/>'
D = svg('<rect width="1024" height="1024" fill="#FF5A1F"/>' + dots +
        '<rect x="444" y="340" width="136" height="136" rx="25" fill="#1A0E09"/><rect x="444" y="548" width="136" height="136" rx="25" fill="#1A0E09"/>')

# E：ちょうど 00 秒。数字の 00 を画面いっぱいに（Inter の輪郭をパスにする）
f = instantiateVariableFont(TTFont(sys.argv[1]), {'wght': 800})
gs = f.getGlyphSet(); g = gs[f.getBestCmap()[ord('0')]]
from fontTools.pens.boundsPen import BoundsPen
bp = BoundsPen(gs); g.draw(bp); x0, y0, x1, y1 = bp.bounds
def zero(cx, cy, w, h, fill):
    sx, sy = w/(x1-x0), h/(y1-y0)
    p = SVGPathPen(gs, ntos=n)
    g.draw(TransformPen(p, (sx, 0, 0, -sy, cx-w/2-x0*sx, cy+h/2+y0*sy)))
    return f'<path fill="{fill}" d="{p.getCommands()}"/>'
W = 412; H = W * (y1-y0) / (x1-x0)  # 縦横の比は書体のまま
E = svg('<rect width="1024" height="1024" fill="#FF5A1F"/>' + zero(294, 512, W, H, '#1A0E09') + zero(730, 512, W, H, '#FFF4EC'))

# F：秒針が真上の目盛りにぴったり重なる瞬間。文字盤の上半分を大写しにする
cx, cy, R = 512, 700, 580
t = ''
for a in (-90, -60, -30, 0, 30, 60, 90):
    t += f'<rect x="{cx-39}" y="{cy-R}" width="78" height="{190 if a else 150}" transform="rotate({a} {cx} {cy})"/>'
F = svg('<rect width="1024" height="1024" fill="#FFC21A"/><g fill="#17130A">' + t + '</g>'
        f'<rect x="{cx-26}" y="{cy-R+150}" width="52" height="{R+10}" fill="#E5301C"/><circle cx="{cx}" cy="{cy}" r="84" fill="#E5301C"/>')

cur = open('../icon.svg').read()
rows = [('今', cur, '点滅するコロン'), ('D', D, 'スタジオの輪'), ('E', E, 'ちょうど 00 秒'), ('F', F, '針が真上に重なる')]
for k, s, _ in rows[1:]: open(f'icon-{k.lower()}.svg', 'w').write(s + '\n')
ic = lambda s, px: f'<div class="i" style="width:{px}px;height:{px}px;border-radius:{px*0.225:.1f}px">{s}</div>'
html = '''<!DOCTYPE html><html lang="ja"><meta charset="utf-8"><title>onsec アイコンの案</title><style>
*{margin:0;box-sizing:border-box}body{width:1240px;background:#D9D7D1;font-family:"Noto Sans CJK JP","Noto Sans JP",sans-serif;color:#17130A;padding:36px}
.r{display:flex;align-items:center;gap:32px;margin-bottom:28px}.n{width:150px}.n b{font-size:34px;display:block}.n span{font-size:16px;color:#55514A}
.i{overflow:hidden;flex:none}.i svg{display:block;width:100%;height:100%}
.h{display:flex;gap:22px;align-items:center;padding:28px;border-radius:14px}.k{background:#101317}.w{background:#fff}</style>'''
for k, s, name in rows:
    html += f'<div class="r"><div class="n"><b>{k}</b><span>{name}</span></div>{ic(s,240)}<div class="h w">{ic(s,120)}{ic(s,60)}{ic(s,29)}</div><div class="h k">{ic(s,120)}{ic(s,60)}{ic(s,29)}</div></div>'
open('index.html', 'w').write(html)
