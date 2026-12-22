# 新しい発想の 3 案（G・H・I）を SVG で書き出し、concept.html に並べる
import math
n = lambda v: f'{v:.1f}'.rstrip('0').rstrip('.')
svg = lambda b: f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1024 1024" role="img" aria-label="onsec"><title>onsec</title>{b}</svg>'
hx = lambda c: [int(c[i:i+2], 16) for i in (1, 3, 5)]
def ramp(stops, t):
    for (a, ca), (b, cb) in zip(stops, stops[1:]):
        if t <= b:
            k = (t-a)/(b-a); return '#%02X%02X%02X' % tuple(round(x+(y-x)*k) for x, y in zip(hx(ca), hx(cb)))
    return stops[-1][1]

# G 一点：大きさの違う円が、全部、真上の一点だけで接している。何周しても必ず 00 秒に戻る
top = 96
G = '<rect width="1024" height="1024" fill="#D8FF3E"/>'
for i, r in enumerate((416, 330, 250, 176, 108, 50)):
    G += f'<circle cx="512" cy="{top+r}" r="{r}" fill="{"#0A2E24" if i % 2 == 0 else "#D8FF3E"}"/>'
G = svg(G)

# H 残像：秒針が 1 周した光の跡を 60 枚の扇で描く。いちばん明るい縁が、真上でぴたりと切れる
st = [(0, '#12060B'), (.35, '#4A0618'), (.7, '#E0122F'), (.9, '#FF5A6E'), (1, '#FFF3F0')]
H = '<rect width="1024" height="1024" fill="#12060B"/>'
for i in range(60):
    a, b = math.radians(i*6-90), math.radians((i+1)*6-90 + (0.4 if i < 59 else 0)); R = 760
    H += f'<path fill="{ramp(st, i/59)}" d="M512 512L{n(512+R*math.cos(a))} {n(512+R*math.sin(a))}L{n(512+R*math.cos(b))} {n(512+R*math.sin(b))}Z"/>'
H = svg(H)

# I 副尺：上と下で間隔の違う目盛り。真ん中の 1 本だけが、上下でぴったりつながる（ノギスの原理）
I = '<rect width="1024" height="1024" fill="#EDEFF2"/>'
w = 74
for k in range(-4, 5):
    if k == 0: continue
    I += f'<rect x="{n(512+k*156-w/2)}" y="0" width="{w}" height="512" fill="#10131A"/>'
    I += f'<rect x="{n(512+k*118-w/2)}" y="512" width="{w}" height="512" fill="#10131A"/>'
I += f'<rect x="{512-w/2:g}" y="0" width="{w}" height="1024" fill="#1540FF"/>'
I = svg(I)

ic = lambda s, px: f'<div class="i" style="width:{px}px;height:{px}px;border-radius:{px*0.225:.1f}px">{s}</div>'
h = '''<!DOCTYPE html><html lang="ja"><meta charset="utf-8"><title>onsec アイコン 新しい発想</title><style>
*{margin:0;box-sizing:border-box}body{width:1240px;background:#D9D7D1;font-family:"Noto Sans CJK JP","Noto Sans JP",sans-serif;color:#17130A;padding:40px}
.g{display:grid;grid-template-columns:repeat(3,1fr);gap:36px}b{font-size:30px;display:block}p{font-size:16px;line-height:1.6;color:#4A463F;min-height:78px}
.i{overflow:hidden;flex:none}.i svg{display:block;width:100%;height:100%}.c>*{margin-bottom:18px}.c>b{margin-bottom:6px}
.h{display:flex;gap:24px;align-items:center;justify-content:center;padding:22px;border-radius:12px}.k{background:#24303D}.w{background:#fff}</style><div class="g">'''
for k, s, t, d in (('G', G, '一点', '大きさの違う円が、真上の一点だけで全部そろう。何周しても必ず 00 秒に戻る。'),
                   ('H', H, '残像', '秒針が 1 周した光の跡を 60 枚の扇で。いちばん明るい縁が、真上でぴたりと切れる。'),
                   ('I', I, '副尺', '上下で間隔の違う目盛り。1 本だけがぴったりつながる。精密に測る道具（ノギス）の原理。')):
    open(f'icon-{k.lower()}.svg', 'w').write(s)
    r = ''.join(ic(s, p) for p in (120, 60, 40, 29))
    h += f'<div class="c"><b>{k}　{t}</b><p>{d}</p>{ic(s,340)}<div class="h w">{r}</div><div class="h k">{r}</div></div>'
open('concept.html', 'w').write(h + '</div>')
