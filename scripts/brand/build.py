# アイコンと文字のロゴを書き出す。使い方: python3 scripts/brand/build.py <Inter の可変書体（woff2）>（fonttools・brotli・Pillow を使う）
# 元の絵は docs/brand/icon-1024.png（scripts/blender/icon3d.py の M2 を 1024 で描いたもの）。
# 小さい表示（ブラウザのタブなど）用の平らな図は、立体と同じ寸法でここで描く。
import sys
from pathlib import Path
from PIL import Image
from fontTools.pens.svgPathPen import SVGPathPen
from fontTools.pens.transformPen import TransformPen
from fontTools.ttLib import TTFont
from fontTools.varLib.instancer import instantiateVariableFont

root = Path(__file__).resolve().parents[2]
BLUE, SHADE, CREAM, RED = '#3F53A3', '#04174F', '#F7ECE1', '#F2282C'
n = lambda v: f'{v:.2f}'.rstrip('0').rstrip('.')
head = lambda w, h: f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {w} {h}" role="img" aria-label="onsec"><title>onsec</title>'

def ring(cx, cy, R, r, g):
    """真上が幅 2g だけ開いた輪"""
    yo, yi = (R*R-g*g)**.5, (r*r-g*g)**.5
    return (f'M{n(cx+g)} {n(cy-yo)}A{n(R)} {n(R)} 0 1 1 {n(cx-g)} {n(cy-yo)}V{n(cy-yi)}'
            f'A{n(r)} {n(r)} 0 1 0 {n(cx+g)} {n(cy-yi)}Z')

def icon(radius):
    cx, cy, R, r, g, up = 512, 556, 344, 223, 58, 135  # up：影が上へ伸びる長さ
    return (head(1024, 1024) +
        f'<clipPath id="i"><circle cx="{cx}" cy="{cy}" r="{r}"/></clipPath>'
        f'<rect width="1024" height="1024"{f" rx={chr(34)}{radius}{chr(34)}" if radius else ""} fill="{BLUE}"/>'
        f'<path fill="{SHADE}" d="M{cx-R} {cy}V{cy-up}A{R} {R} 0 0 1 {cx+R} {cy-up}V{cy}Z"/>'
        f'<path fill="{BLUE}" d="M{cx-g} {cy-R-up-4}H{cx+g}V{cy}H{cx-g}Z"/>'
        f'<g clip-path="url(#i)"><path fill="{SHADE}" d="M0 0H1024V1024H0Z"/><circle cx="{cx}" cy="{cy-up}" r="{r}" fill="{BLUE}"/>'
        f'<path fill="{BLUE}" d="M{cx-g} 0H{cx+g}V{cy-up}H{cx-g}Z"/></g>'
        f'<rect x="{cx-37}" y="225" width="74" height="340" rx="10" fill="{SHADE}"/>'
        f'<path fill="{CREAM}" d="{ring(cx, cy, R, r, g)}"/>'
        f'<rect x="{cx-37}" y="549" width="74" height="168" rx="10" fill="{RED}"/></svg>\n')

def wordmark(font, ground, ink):
    f = instantiateVariableFont(TTFont(font), {'wght': 520})
    gs, cm, upm = f.getGlyphSet(), f.getBestCmap(), f['head'].unitsPerEm
    size = 300; k = size/upm; base = 312; xh = f['OS/2'].sxHeight*k
    R = xh/2+5; r = R*223/344; g = R*58/344; cx = 120+R; cy = base-xh/2
    w = R*37/344
    # 「o」はアイコンの輪。中に赤い針
    out = f'<path fill="{ink}" d="{ring(cx, cy, R, r, g)}"/><rect x="{n(cx-w)}" y="{n(cy-R*7/344)}" width="{n(2*w)}" height="{n(R*168/344)}" rx="{n(R*10/344)}" fill="{RED}"/>'
    x = cx+R+size*.045; d = ''
    for c in 'nsec':
        g_ = gs[cm[ord(c)]]; p = SVGPathPen(gs, ntos=n)
        g_.draw(TransformPen(p, (k, 0, 0, -k, x, base))); d += p.getCommands(); x += g_.width*k-size*.02
    W = round(x+size*.02+105)
    return head(W, 460) + (f'<rect width="{W}" height="460" fill="{ground}"/>' if ground else '') + out + f'<path fill="{ink}" d="{d}"/></svg>\n'

(root/'docs/brand/icon.svg').write_text(icon(0))
(root/'web/public/icon.svg').write_text(icon(230))
(root/'docs/brand/wordmark.svg').write_text(wordmark(sys.argv[1], BLUE, CREAM))

m = Image.open(root/'docs/brand/icon-1024.png').convert('RGB')
def rounded(px):
    """角を丸めて透明にした PNG（ホーム画面に置いたとき、そのまま出る所のため）"""
    big = Image.new('L', (px*4, px*4), 0)
    from PIL import ImageDraw
    ImageDraw.Draw(big).rounded_rectangle((0, 0, px*4-1, px*4-1), px*4*.225, fill=255)
    im = m.resize((px, px), Image.LANCZOS).convert('RGBA'); im.putalpha(big.resize((px, px), Image.LANCZOS)); return im
m.save(root/'ios/App/Assets.xcassets/AppIcon.appiconset/icon-1024.png', optimize=True)
m.resize((180, 180), Image.LANCZOS).save(root/'web/public/apple-touch-icon.png', optimize=True)
for px in (192, 512): rounded(px).save(root/f'web/public/icon-{px}.png', optimize=True)
# maskable は端から 10% が切られることがあるので、絵を 8 割の大きさにして、まわりを地の色で延ばす
c = Image.new('RGB', (512, 512)); s = m.resize((410, 410), Image.LANCZOS)
c.paste(s.resize((512, 512))); e = s.crop((0, 0, 410, 1)).resize((512, 52)); b = s.crop((0, 409, 410, 410)).resize((512, 52))
l = s.crop((0, 0, 1, 410)).resize((51, 410)); q = s.crop((409, 0, 410, 410)).resize((51, 410))
c.paste(e, (0, 0)); c.paste(b, (0, 460)); c.paste(l, (0, 51)); c.paste(q, (461, 51)); c.paste(s, (51, 51))
c.save(root/'web/public/icon-maskable-512.png', optimize=True)
