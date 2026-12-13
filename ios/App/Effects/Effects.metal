// 背景エフェクト20種（Web の web/src/effects/catalog.ts の WebGL2 シェーダーを Metal に写したもの）。
//
// 決まり（Web と同じ）：
// - 透明な面に描き、背景（色・画像）の上に重ねる。
// - 全画面の種類は、明るさの値 v（0〜0.5 に収める）× 強さ の濃さで指定色を重ねる。
// - 粒子の種類は、1粒の濃さを 0.5 × 強さ までにして重ねる。粒が重なった所はこれより明るくなる。
// - t：速さを掛けた経過秒。sec：秒の中の位置（0〜1）。min：分の中の位置（0〜1）。
// 番号は OnSecCore の EffectDefs.swift の並び（index）。
// GLSL との違い：画面の座標は Metal では左上が原点なので、Web の gl_FragCoord（左下が原点）に直してから使う。
// mod は GLSL と同じ（負の数で fmod と違う）glmod を使う。

#include <metal_stdlib>
using namespace metal;

/// a = (幅, 高さ, t, sec)、b = (min, 粒子の数, 強さ, 番号)、fg = (色 r, g, b, 0)
struct FxUniforms {
    float4 a;
    float4 b;
    float4 fg;
};

static float hash(float2 p) {
    p = fract(p * float2(123.34, 456.21));
    p += dot(p, p + 45.32);
    return fract(p.x * p.y);
}
static float noise(float2 p) {
    float2 i = floor(p), f = fract(p);
    float2 u = f * f * (3. - 2. * f);
    return mix(mix(hash(i), hash(i + float2(1, 0)), u.x), mix(hash(i + float2(0, 1)), hash(i + float2(1, 1)), u.x), u.y);
}
static float fbm(float2 p) {
    float v = 0., a = .5;
    for (int i = 0; i < 5; i++) { v += a * noise(p); p = p * 2.03 + float2(17.1, 9.2); a *= .5; }
    return v;
}
static uint pcg(uint v) {
    uint st = v * 747796405u + 2891336453u;
    uint w = ((st >> ((st >> 28u) + 4u)) ^ st) * 277803737u;
    return (w >> 22u) ^ w;
}
static float rnd(float s, float k) { return float(pcg(uint(s) * 64u + uint(k * 10.))) / 4294967295.; }
/// GLSL の mat2(c,-s,s,c) と同じ（列ごとに並べる）
static float2x2 rot(float a) { float c = cos(a), s = sin(a); return float2x2(float2(c, -s), float2(s, c)); }
static float2 glmod(float2 x, float2 y) { return x - y * floor(x / y); }

// MARK: 全画面

struct FullOut { float4 position [[position]]; };

vertex FullOut fx_full_vertex(uint vid [[vertex_id]]) {
    float2 p = float2((vid << 1) & 2, vid & 2);
    FullOut o;
    o.position = float4(p * 2. - 1., 0., 1.);
    return o;
}

fragment float4 fx_field(FullOut in [[stage_in]], constant FxUniforms &u [[buffer(0)]]) {
    float2 res = u.a.xy;
    // Web の gl_FragCoord（左下が原点）
    float2 fc = float2(in.position.x, res.y - in.position.y);
    float2 uv = fc / res;
    float2 p = (fc - .5 * res) / res.y;
    float t = u.a.z, sec = u.a.w, minute = u.b.x;
    int id = int(u.b.w + .5);
    float v = 0.;
    switch (id) {
    case 0: { // さざ波
        float y = p.y * 14. + sin(p.x * 2.2 + t * .6) * 1.4 + sin(p.x * 5.1 - t * .4) * .5;
        v = pow(.5 + .5 * sin(y), 24.) * .32;
        break;
    }
    case 1: { // うねり
        float2 q = float2(fbm(p * 1.6 + t * .05), fbm(p * 1.6 + float2(5.2, 1.3) - t * .04));
        v = fbm(p * 1.8 + 2.5 * q + t * .03);
        v = smoothstep(.35, .9, v) * .45;
        break;
    }
    case 2: { // 等高線
        float h = fbm(p * 1.4 + float2(t * .02, -t * .015)) * 9.;
        float f = abs(fract(h) - .5);
        v = (1. - smoothstep(.0, .05, f)) * .5;
        break;
    }
    case 3: { // オーロラ
        float x = p.x * 1.3;
        float c = 0.;
        for (int i = 0; i < 3; i++) {
            float fi = float(i);
            float w = sin(x * (2. + fi) + t * (.15 + fi * .05) + fi * 2.) * .18 + fbm(float2(x * 2. + fi, t * .08)) * .3 - .1 + fi * .08;
            c += exp(-pow((p.y - w) * 7., 2.)) * smoothstep(-.6, .4, p.y) * (.55 - fi * .12);
        }
        v = c * .45;
        break;
    }
    case 4: { // 水面のきらめき
        float2 q = p * 3.;
        float c = 0.;
        for (int n = 0; n < 3; n++) {
            float fn = float(n);
            q = q * rot(.7) + float2(sin(t * .2 + fn), cos(t * .17 + fn * 2.));
            c += pow(abs(sin(q.x * 2. + sin(q.y * 1.7 + t * .3))) * abs(sin(q.y * 2.3 + sin(q.x * 1.3 - t * .25))), 6.);
        }
        v = c * .35;
        break;
    }
    case 5: { // 格子のモアレ
        float2 a = p * rot(t * .02) * 28.;
        float2 b = p * rot(-t * .017 + .05) * 28.6;
        float g1 = max(smoothstep(.42, .5, abs(fract(a.x) - .5)), smoothstep(.42, .5, abs(fract(a.y) - .5)));
        float g2 = max(smoothstep(.42, .5, abs(fract(b.x) - .5)), smoothstep(.42, .5, abs(fract(b.y) - .5)));
        v = (g1 * g2) * .42 + (g1 + g2) * .04;
        break;
    }
    case 6: { // 秒の波紋
        float r = length(p);
        float c = 0.;
        for (int k = 0; k < 4; k++) {
            float age = sec + float(k);
            float rad = age * .45;
            c += exp(-pow((r - rad) * 40., 2.)) * (1. - age / 4.);
        }
        v = c * .5;
        break;
    }
    case 7: { // 六角形の呼吸
        float2 q = p * 9.;
        float2 r = float2(1., 1.732);
        float2 h = r * .5;
        float2 a = glmod(q, r) - h;
        float2 b = glmod(q - h, r) - h;
        float2 gv = dot(a, a) < dot(b, b) ? a : b;
        float2 cid = q - gv;
        float e = max(abs(gv.x) * .866 + abs(gv.y) * .5, abs(gv.y));
        float br = noise(cid * .35 + t * .12);
        float edge = smoothstep(.47, .5, e);
        v = edge * .16 + (1. - edge) * br * br * .14;
        break;
    }
    case 8: { // 細胞の漂い
        float2 q = p * 4.;
        float2 i = floor(q), f = fract(q);
        float d1 = 8., d2 = 8.;
        for (int y = -1; y <= 1; y++) {
            for (int x = -1; x <= 1; x++) {
                float2 g = float2(x, y);
                float2 o2 = float2(hash(i + g), hash(i + g + 3.7));
                o2 = .5 + .45 * sin(t * .25 + 6.28 * o2);
                float d = length(g + o2 - f);
                if (d < d1) { d2 = d1; d1 = d; } else if (d < d2) { d2 = d; }
            }
        }
        v = (1. - smoothstep(0., .06, d2 - d1)) * .45;
        break;
    }
    case 9: { // 走査線
        float lines = .5 + .5 * sin(fc.y * 1.2);
        float sweep = exp(-pow((uv.y - (1. - sec)) * 9., 2.));
        v = lines * .08 + sweep * .35;
        break;
    }
    case 10: { // 分の放射線（12時の向きの線が 00 秒。今の秒の線を頭に、反時計回りへ尾を引く）
        float a = fract(atan2(p.x, p.y) / 6.2832);
        float k = fract(a * 60.);
        float r = length(p);
        float line = smoothstep(.40, .47, abs(k - .5));
        float head = (floor(minute * 60.) + .5) / 60.;
        float sweep = fract(head - a);
        float trail = exp(-sweep * 10.);
        v = line * smoothstep(.15, .6, r) * (.08 + trail * .32);
        break;
    }
    case 11: { // 斜めの縞
        float s = (p.x + p.y) * 10. + t * .4;
        float w = .5 + .5 * sin(s);
        v = smoothstep(.85, 1., w) * .3 * (.6 + .4 * sin(p.x * 2. + t * .2));
        break;
    }
    case 18: { // ゆらぐ光
        float2 c1 = float2(sin(t * .07) * .6, cos(t * .05) * .3);
        float2 c2 = float2(cos(t * .06 + 2.) * .7, sin(t * .08 + 1.) * .35);
        v = exp(-dot(p - c1, p - c1) * 2.2) * .22 + exp(-dot(p - c2, p - c2) * 3.) * .16;
        break;
    }
    case 19: { // 光の玉
        float c = 0.;
        for (int i = 0; i < 24; i++) {
            float fi = float(i);
            float2 c0 = float2(hash(float2(fi, 1.)) * 2. - 1., hash(float2(fi, 2.)) * 1.2 - .6);
            c0.x *= res.x / res.y * .5;
            c0 += float2(sin(t * .05 + fi), cos(t * .04 + fi * 1.3)) * .15;
            float r = .04 + .09 * hash(float2(fi, 3.));
            float d = length(p - c0);
            c += (1. - smoothstep(r * .85, r, d)) * (.07 + .07 * hash(float2(fi, 4.)));
        }
        v = c;
        break;
    }
    default:
        break;
    }
    float fxA = clamp(v, 0., .5) * u.b.z;
    return float4(u.fg.rgb * fxA, fxA);
}

// MARK: 粒子

struct PointOut {
    float4 position [[position]];
    float size [[point_size]];
    float alpha;
};

vertex PointOut fx_points_vertex(uint vid [[vertex_id]], constant FxUniforms &u [[buffer(0)]]) {
    float2 res = u.a.xy;
    float t = u.a.z, sec = u.a.w, n = u.b.y;
    int id = int(u.b.w + .5);
    float s = float(vid);
    float2 pos = float2(0.);
    float size = 0., alpha = 0.;
    switch (id) {
    case 12: { // 粒子の流れ（粒ごとに独立した乱数で高さを決め、流れの曲がりは場所だけで決める）
        float y0 = rnd(s, 9.1);
        float sp = .02 + .03 * rnd(s, 4.4);
        float x = fract(rnd(s, 1.7) + t * sp);
        float bend = fbm(float2(x * 2.5 + t * .02, y0 * 3.)) - .5;
        float y = y0 + .10 * bend + .03 * sin(x * 6.2832 * 1.5 + y0 * 13. + t * .25);
        pos = float2(x, y) * 2. - 1.;
        size = 1.6 + 1.6 * rnd(s, 2.2);
        alpha = .5 + .5 * sin(3.1416 * x);
        break;
    }
    case 13: { // 星空
        float3 r = float3(rnd(s, 1.), rnd(s, 2.), rnd(s, 3.));
        float z = .2 + .8 * r.z;
        float2 q = fract(r.xy + float2(t * .004 / z, 0.));
        pos = q * 2. - 1.;
        size = (1.4 + 2.4 * (1. - z));
        alpha = (.4 + .6 * (1. - z)) * (.6 + .4 * sin(t * 2. + s));
        break;
    }
    case 14: { // 渦巻き
        float r = pow(rnd(s, 5.), .6) * 1.15;
        float arm = floor(rnd(s, 6.) * 3.);
        float a = r * 5.5 + arm * 2.094 - t * .06 / (r + .3) + (rnd(s, 7.) - .5) * .5 / (r + .2) * .3;
        float2 q = float2(cos(a), sin(a)) * r;
        q.x *= res.y / res.x;
        pos = q * float2(1., .9);
        size = 1.6 + 1.6 * rnd(s, 8.);
        alpha = .4 + .6 * (1. - r);
        break;
    }
    case 15: { // 雪
        float z = .25 + .75 * rnd(s, 3.);
        float y = fract(rnd(s, 1.) - t * .03 * z);
        float x = fract(rnd(s, 2.) + .02 * sin(t * .5 * z + s));
        pos = float2(x, y) * 2. - 1.;
        size = (.8 + 2.6 * z);
        alpha = .3 + .6 * z;
        break;
    }
    case 16: { // 粒子の波面
        float cols = floor(sqrt(n * 2.));
        float rows = floor(n / cols);
        float gx = fmod(s, cols) / (cols - 1.) - .5;
        float gz = floor(s / cols) / max(rows - 1., 1.);
        float h = .08 * sin(gx * 9. + t * .8) + .06 * sin(gz * 11. - t * .6) + .04 * sin((gx + gz) * 17. + t);
        float zz = 1.2 + gz * 3.;
        float2 q = float2(gx * 3.2 / zz, (h - .35) / zz * 1.8);
        q.x *= res.y / res.x * 1.8;
        pos = q * 1.6;
        size = 2.2 / zz * 1.8 * sqrt(20000. / n);
        alpha = .9 * (1. - gz * .7);
        break;
    }
    case 17: { // 秒の引力
        float a = rnd(s, 1.) * 6.2832 + t * (.05 + .1 * rnd(s, 2.));
        float base = .15 + .85 * sqrt(rnd(s, 3.));
        float pull = 1. - .18 * exp(-sec * 6.);
        float2 q = float2(cos(a), sin(a)) * base * pull;
        q.x *= res.y / res.x;
        pos = q * float2(1.25, 1.05);
        size = 1.5 + 1.5 * rnd(s, 4.);
        alpha = .4 + .5 * (1. - base * .6);
        break;
    }
    default:
        break;
    }
    PointOut o;
    o.position = float4(pos, 0., 1.);
    o.size = size * res.y / 700.;
    o.alpha = alpha;
    return o;
}

fragment float4 fx_points_fragment(PointOut in [[stage_in]], float2 pc [[point_coord]], constant FxUniforms &u [[buffer(0)]]) {
    float2 c = pc - .5;
    float a = smoothstep(.5, .2, length(c)) * clamp(in.alpha, 0., 1.) * .5 * u.b.z;
    return float4(u.fg.rgb * a, a);
}
