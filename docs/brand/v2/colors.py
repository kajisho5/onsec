# オレンジ以外の色の見本。D（スタジオの輪）と E（00）の形を 4 つの色で並べて colors.html を作る
import re
D, E = open('icon-d.svg').read(), open('icon-e.svg').read()
# 名前, 由来, 地, 光る点, 消えた点, 真ん中の「:」, 00 の左, 00 の右
C = [
 ('1', '赤い LED', '放送局の時計そのもの', '#0D0B0B', '#FF2B1F', '#3D1411', '#FF2B1F', '#FF2B1F', '#FFF1EC'),
 ('2', '蛍光イエロー', '現場の目印テープ', '#E6FF2A', '#12140A', '#B9CF1B', '#12140A', '#12140A', '#7E8F0C'),
 ('3', '青', 'ブルーバックの青', '#1540FF', '#FFFFFF', '#0E2DBD', '#FFFFFF', '#FFFFFF', '#9DB1FF'),
 ('4', '白', '文字盤の白。12 の点だけ赤', '#F2F1ED', '#16181A', '#C9C7C0', '#16181A', '#16181A', '#E3261B'),
]
def paint(s, m): return re.sub('|'.join(m), lambda x: m[x.group()], s)
def d(c):
    s = paint(D, {'#FF5A1F': c[3], '#FFF4EC': c[4], '#C93D0B': c[5], '#1A0E09': c[6]})
    return s.replace(f'fill="{c[4]}"', 'fill="#E3261B"', 1) if c[0] == '4' else s
def e(c): return paint(E, {'#FF5A1F': c[3], '#1A0E09': c[7], '#FFF4EC': c[8]})
ic = lambda s, px: f'<div class="i" style="width:{px}px;height:{px}px;border-radius:{px*0.225:.1f}px">{s}</div>'
h = '''<!DOCTYPE html><html lang="ja"><meta charset="utf-8"><title>onsec アイコンの色</title><style>
*{margin:0;box-sizing:border-box}body{width:1240px;background:#D9D7D1;font-family:"Noto Sans CJK JP","Noto Sans JP",sans-serif;color:#17130A;padding:36px}
.g{display:grid;grid-template-columns:repeat(4,1fr);gap:30px}.n b{font-size:26px;display:block}.n span{font-size:15px;color:#55514A}
.i{overflow:hidden;flex:none}.i svg{display:block;width:100%;height:100%}
.c>*{margin-bottom:18px}.h{display:flex;gap:16px;align-items:center;justify-content:center;padding:16px;border-radius:12px}.k{background:#24303D}.w{background:#fff}.t{font-size:15px;color:#55514A;margin-bottom:6px}</style><div class="g">'''
for c in C:
    h += f'<div class="c"><div class="n"><b>{c[0]}　{c[1]}</b><span>{c[2]}</span></div>'
    for k, s in (('D', d(c)), ('E', e(c))):
        open(f'icon-{k.lower()}{c[0]}.svg', 'w').write(s)
        h += f'<div class="t">{k}{c[0]}</div>{ic(s,240)}<div class="h w">{ic(s,60)}{ic(s,40)}{ic(s,29)}</div><div class="h k">{ic(s,60)}{ic(s,40)}{ic(s,29)}</div>'
    h += '</div>'
open('colors.html', 'w').write(h + '</div>')
