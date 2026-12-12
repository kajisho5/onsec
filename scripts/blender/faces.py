"""Blender で描くアナログ時計（実物風）の部品を書き出す。

使い方（Blender 5.3 で確認）:
  blender -b -P scripts/blender/faces.py -- <出力フォルダ> [解像度]

文字盤ごとに、真上から（正射影）次の透明な PNG を書き出す。どれも同じ大きさ・同じ中心で、
針は 12 時を向いている。アプリは針の画像を時刻の角度に回して重ねる（web/src/clock/photoFaces.ts）。
  dial.png     文字盤（針なし。秒の点・目盛りは消えた状態）
  dial-on.png  秒の点・目盛りがすべて光った文字盤（秒を「光る点」で見せる文字盤だけ）
  hour.png / minute.png / second.png / cap.png
画像の一辺は、文字盤の座標の 300（-150〜150）にあたる。
"""
import bpy, math, os, sys

argv = sys.argv[sys.argv.index("--") + 1:]
OUT = argv[0]
RES = int(argv[1]) if len(argv) > 1 else 1024
HALF = 1.16  # 画像の半分の幅（Blender の単位）。文字盤の座標 150 にあたる


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.device = "CPU"
    sc.cycles.samples = 96
    sc.cycles.use_denoising = True
    sc.render.resolution_x = sc.render.resolution_y = RES
    sc.render.film_transparent = True
    sc.render.image_settings.file_format = "PNG"
    sc.render.image_settings.color_mode = "RGBA"
    sc.view_settings.view_transform = "AgX"
    sc.view_settings.look = "AgX - Medium High Contrast"
    w = bpy.data.worlds.new("w")
    sc.world = w
    w.use_nodes = True
    w.node_tree.nodes["Background"].inputs[0].default_value = (0.03, 0.032, 0.035, 1)
    cam = bpy.data.cameras.new("cam")
    cam.type = "ORTHO"
    cam.ortho_scale = HALF * 2
    o = bpy.data.objects.new("cam", cam)
    sc.collection.objects.link(o)
    o.location = (0, 0, 5)
    sc.camera = o
    return sc


def mat(name, color, metal=0.0, rough=0.4, emit=None, strength=0.0, aniso=0.0, coat=0.0, trans=0.0):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*color, 1)
    b.inputs["Metallic"].default_value = metal
    b.inputs["Roughness"].default_value = rough
    if aniso:
        b.inputs["Anisotropic"].default_value = aniso
    if coat:
        b.inputs["Coat Weight"].default_value = coat
    if trans:
        b.inputs["Transmission Weight"].default_value = trans
    if emit:
        b.inputs["Emission Color"].default_value = (*emit, 1)
        b.inputs["Emission Strength"].default_value = strength
    return m


ROLE = {}  # オブジェクト名 → 役割（dial / hour / minute / second / cap）


def tag(o, role):
    ROLE[o.name] = role
    return o


def put(o, m):
    o.data.materials.append(m)
    return o


def cyl(r, depth, z, m, verts=128):
    bpy.ops.mesh.primitive_cylinder_add(vertices=verts, radius=r, depth=depth, location=(0, 0, z))
    o = bpy.context.object
    bpy.ops.object.shade_smooth()
    return put(o, m)


def ring(r_out, r_in, depth, z, m, bevel=0.0):
    o = cyl(r_out, depth, z, m)
    hole = cyl(r_in, depth * 3, z, m)
    mod = o.modifiers.new("b", "BOOLEAN")
    mod.object = hole
    mod.operation = "DIFFERENCE"
    bpy.context.view_layer.objects.active = o
    bpy.ops.object.modifier_apply(modifier="b")
    bpy.data.objects.remove(hole)
    if bevel:
        bv = o.modifiers.new("bv", "BEVEL")
        bv.width = bevel
        bv.segments = 4
    return o


def box(size, loc, m, rot_z=0.0, bevel=0.0):
    bpy.ops.mesh.primitive_cube_add(size=1, location=loc)
    o = bpy.context.object
    o.scale = size
    o.rotation_euler[2] = rot_z
    bpy.ops.object.transform_apply(scale=True)
    if bevel:
        bv = o.modifiers.new("bv", "BEVEL")
        bv.width = bevel
        bv.segments = 3
    return put(o, m)


def sphere(r, loc, m):
    bpy.ops.mesh.primitive_uv_sphere_add(radius=r, location=loc, segments=24, ring_count=12)
    o = bpy.context.object
    bpy.ops.object.shade_smooth()
    return put(o, m)


def hand(length, tail, width, z, m, thick=0.012):
    """12 時を向いた針。軸は原点"""
    return box((width, length + tail, thick), (0, (length - tail) / 2, z), m, bevel=min(width, thick) * 0.3)


def light(loc, size, power):
    l = bpy.data.lights.new("l", "AREA")
    l.size = size
    l.energy = power
    o = bpy.data.objects.new("l", l)
    o.location = loc
    o.visible_camera = False
    bpy.context.scene.collection.objects.link(o)
    d = -o.location
    o.rotation_euler = d.to_track_quat("-Z", "Y").to_euler()
    return o


# 秒の点・目盛りの「光っている」「消えている」の2つの材質を、書き出しのたびに入れ替える
LIT = []  # (オブジェクト, 光る材質, 消えた材質)


def lit(o, on, off):
    LIT.append((o, on, off))
    return put(o, off)


# ---------------------------------------------------------------- 文字盤


def studio():
    """スタジオ実物：黒い文字盤、アルミの縁、外周の 60 個の点が秒の数だけ光る"""
    alu = mat("alu", (0.75, 0.76, 0.78), metal=1, rough=0.28, aniso=0.5)
    tag(ring(1.08, 0.98, 0.14, 0.03, alu, bevel=0.03), "dial")
    tag(cyl(0.99, 0.04, -0.02, mat("dial", (0.012, 0.012, 0.013), rough=0.7)), "dial")
    white = mat("w", (0.92, 0.92, 0.9), rough=0.4)
    on = mat("on", (1, 0.3, 0.12), emit=(1, 0.25, 0.08), strength=22)
    off = mat("off", (0.12, 0.05, 0.04), rough=0.5)
    for i in range(60):
        a = math.radians(i * 6)
        tag(lit(sphere(0.022, (0.9 * math.sin(a), 0.9 * math.cos(a), 0.01), on), on, off), "dial")
    for i in range(12):
        a = math.radians(i * 30)
        tag(box((0.035, 0.14, 0.02), (0.74 * math.sin(a), 0.74 * math.cos(a), 0.01), white, rot_z=-a, bevel=0.006), "dial")
    tag(hand(0.48, 0.08, 0.055, 0.03, white), "hour")
    tag(hand(0.7, 0.08, 0.04, 0.05, white), "minute")
    tag(cyl(0.05, 0.04, 0.07, white), "cap")
    light((-1.5, 2, 3), 2.5, 240)
    light((2, -1, 2), 2, 60)
    return True


def steel():
    """金属の腕時計：鋼の文字盤、磨いた植字の目盛り、赤い秒針"""
    tag(ring(1.08, 0.98, 0.16, 0.04, mat("bezel", (0.86, 0.87, 0.9), metal=1, rough=0.12), bevel=0.04), "dial")
    tag(cyl(0.99, 0.04, -0.02, mat("steel", (0.3, 0.32, 0.35), metal=1, rough=0.5)), "dial")
    polish = mat("polish", (0.92, 0.93, 0.95), metal=1, rough=0.2)
    for i in range(12):
        a = math.radians(i * 30)
        wide = 0.07 if i % 3 == 0 else 0.04
        tag(box((wide, 0.17, 0.035), (0.76 * math.sin(a), 0.76 * math.cos(a), 0.02), polish, rot_z=-a, bevel=0.01), "dial")
    dark = mat("dark", (0.04, 0.045, 0.05), metal=0.6, rough=0.3)
    for i in range(60):
        if i % 5:
            a = math.radians(i * 6)
            tag(box((0.008, 0.04, 0.004), (0.93 * math.sin(a), 0.93 * math.cos(a), 0.002), dark, rot_z=-a), "dial")
    tag(hand(0.5, 0.06, 0.06, 0.04, polish, thick=0.02), "hour")
    tag(hand(0.76, 0.06, 0.045, 0.06, polish, thick=0.02), "minute")
    red = mat("red", (0.85, 0.06, 0.03), rough=0.3, coat=1)
    tag(hand(0.88, 0.22, 0.016, 0.08, red), "second")
    tag(cyl(0.045, 0.04, 0.09, red), "cap")
    light((-1.8, 2.2, 3), 2.5, 300)
    light((2, -1.4, 1.6), 3, 90)
    return False


def glass():
    """ガラスと光：すりガラスの奥で光る目盛り。秒の数だけ細い目盛りが光る（5 秒ごとの目盛りはいつも光る）"""
    tag(cyl(1.05, 0.06, -0.06, mat("back", (0.015, 0.02, 0.025), rough=0.6)), "dial")
    glow = mat("glow", (0.5, 0.9, 1), emit=(0.35, 0.85, 1), strength=9)
    dim = mat("dim", (0.05, 0.08, 0.1), rough=0.5)
    for i in range(60):
        a = math.radians(i * 6)
        big = i % 5 == 0
        o = box((0.022 if big else 0.012, 0.13 if big else 0.07, 0.01), (0.86 * math.sin(a), 0.86 * math.cos(a), -0.025), glow, rot_z=-a)
        tag(o if big else lit(o, glow, dim), "dial")
    tag(cyl(1.02, 0.03, 0.0, mat("frost", (0.9, 0.95, 1), rough=0.35, trans=1)), "dial")
    tag(ring(1.08, 1.0, 0.12, 0.0, mat("frame", (0.05, 0.05, 0.055), metal=0.8, rough=0.35), bevel=0.02), "dial")
    white = mat("w", (0.95, 0.96, 0.97), rough=0.3)
    tag(hand(0.48, 0.06, 0.05, 0.04, white, thick=0.016), "hour")
    tag(hand(0.72, 0.06, 0.035, 0.06, white, thick=0.016), "minute")
    tag(cyl(0.04, 0.03, 0.08, white), "cap")
    light((-1.5, 2, 3), 2, 120)
    return True


def render(sc, path, roles, lit_on):
    for o in bpy.data.objects:
        role = ROLE.get(o.name)
        if role is not None:
            o.hide_render = role not in roles
    for o, on, off in LIT:
        o.data.materials[0] = on if lit_on else off
    sc.render.filepath = path
    bpy.ops.render.render(write_still=True)


for name, build in {"studio": studio, "steel": steel, "glass": glass}.items():
    ROLE.clear()
    LIT.clear()
    sc = reset()
    has_lit = build()
    d = os.path.join(OUT, name)
    os.makedirs(d, exist_ok=True)
    render(sc, os.path.join(d, "dial.png"), {"dial"}, False)
    if has_lit:
        render(sc, os.path.join(d, "dial-on.png"), {"dial"}, True)
    for part in ("hour", "minute", "second", "cap"):
        if any(r == part for r in ROLE.values()):
            render(sc, os.path.join(d, f"{part}.png"), {part}, False)
