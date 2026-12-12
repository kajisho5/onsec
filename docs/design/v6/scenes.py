"""onsec のロゴ案とアナログ時計案を Blender で描く見本。
使い方: blender -b -P scenes.py -- <scene名> <出力png> [解像度]
"""
import bpy, bmesh, math, sys
from mathutils import Vector

argv = sys.argv[sys.argv.index("--") + 1:]
SCENE, OUT = argv[0], argv[1]
RES = int(argv[2]) if len(argv) > 2 else 800

# 架空の時刻 10:08:42
H, M, S = 10, 8, 42


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.device = "CPU"
    sc.cycles.samples = 48
    sc.cycles.use_denoising = True
    sc.render.resolution_x = sc.render.resolution_y = RES
    sc.render.film_transparent = False
    sc.view_settings.view_transform = "AgX"
    sc.view_settings.look = "AgX - Medium High Contrast"
    w = bpy.data.worlds.new("w")
    sc.world = w
    w.use_nodes = True
    w.node_tree.nodes["Background"].inputs[0].default_value = (0.03, 0.032, 0.035, 1)
    w.node_tree.nodes["Background"].inputs[1].default_value = 1.0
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


def put(obj, m):
    obj.data.materials.append(m)
    return obj


def cyl(r, depth, z, m, verts=128, name="c"):
    bpy.ops.mesh.primitive_cylinder_add(vertices=verts, radius=r, depth=depth, location=(0, 0, z))
    o = bpy.context.object
    o.name = name
    bpy.ops.object.shade_smooth()
    return put(o, m)


def ring(r_out, r_in, depth, z, m, bevel=0.0):
    o = cyl(r_out, depth, z, m, name="ring")
    hole = cyl(r_in, depth * 3, z, m, name="hole")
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


def hand(length, tail, width, z, angle_deg, m, thick=0.012, tip=0.0):
    """12時を 0 度、時計回り。軸は原点"""
    L = length + tail
    o = box((width, L, thick), (0, (length - tail) / 2, z), m, bevel=min(width, thick) * 0.3)
    bpy.ops.object.origin_set(type="ORIGIN_CURSOR")
    o.rotation_euler[2] = -math.radians(angle_deg)
    return o


def camera(z=3.2, lens=85, tilt=0.0, y=0.0):
    cam = bpy.data.cameras.new("cam")
    cam.lens = lens
    o = bpy.data.objects.new("cam", cam)
    bpy.context.scene.collection.objects.link(o)
    o.location = (0, y, z)
    o.rotation_euler = (math.radians(tilt), 0, 0)
    bpy.context.scene.camera = o
    return o


def area_light(loc, size, power, rot=(0, 0, 0), color=(1, 1, 1)):
    l = bpy.data.lights.new("l", "AREA")
    l.size = size
    l.energy = power
    l.color = color
    o = bpy.data.objects.new("l", l)
    o.location = loc
    o.rotation_euler = rot
    o.visible_camera = False
    o.visible_glossy = True
    bpy.context.scene.collection.objects.link(o)
    look_at(o, Vector((0, 0, 0)))
    return o


def look_at(o, target):
    d = target - Vector(o.location)
    o.rotation_euler = d.to_track_quat("-Z", "Y").to_euler()


def hand_angles():
    s = S * 6
    mi = (M + S / 60) * 6
    h = ((H % 12) + M / 60) * 30
    return h, mi, s


def text(body, size, loc, m, font=None, extrude=0.004, align="CENTER"):
    bpy.ops.object.text_add(location=loc)
    o = bpy.context.object
    o.data.body = body
    o.data.size = size
    o.data.extrude = extrude
    o.data.align_x = align
    o.data.align_y = "CENTER"
    if font:
        o.data.font = bpy.data.fonts.load(font)
    return put(o, m)


INTER = "/home/user/onsec/node_modules/@fontsource-variable/inter/files/inter-latin-wght-normal.woff2"

# ---------------------------------------------------------------- ロゴ案


def logo_dots():
    """A 点の輪：60個の点、12時の1個だけが光る（スタジオ時計の 00 秒）"""
    sc = reset()
    base = mat("base", (0.018, 0.019, 0.021), rough=0.6)
    box((3.4, 3.4, 0.2), (0, 0, -0.1), base, bevel=0.3)
    off = mat("off", (0.23, 0.24, 0.25), metal=0.9, rough=0.3)
    on = mat("on", (1, 0.42, 0.12), emit=(1, 0.36, 0.08), strength=26)
    for i in range(60):
        a = math.radians(i * 6)
        big = i % 5 == 0
        r = 0.045 if big else 0.028
        sphere(r, (0.72 * math.sin(a), 0.72 * math.cos(a), r * 0.55), on if i == 0 else off)
    camera(z=3.6, lens=70, tilt=0)
    area_light((-1.5, 1.8, 3), 2.5, 260)
    area_light((2, -1.5, 1.5), 3, 60)
    render(sc)


def logo_hand():
    """B ゼロ秒の針：削り出しの輪（0）と、12時を指す赤い秒針"""
    sc = reset()
    alu = mat("alu", (0.82, 0.83, 0.85), metal=1, rough=0.22, aniso=0.6)
    base = mat("base", (0.03, 0.031, 0.034), rough=0.6)
    box((3.4, 3.4, 0.2), (0, 0, -0.1), base, bevel=0.3)
    ring(0.78, 0.6, 0.16, 0.08, alu, bevel=0.02)
    red = mat("red", (0.9, 0.08, 0.04), rough=0.35, coat=1)
    hand(0.74, 0.22, 0.045, 0.2, 0, red, thick=0.03)
    cyl(0.07, 0.06, 0.22, red, name="cap")
    camera(z=3.9, lens=70)
    area_light((-2, 2, 3), 3, 320)
    area_light((2.5, -0.5, 1.2), 2, 120)
    render(sc)


def logo_seg():
    """C 7セグの 00：黒いガラスの奥で光る「00」"""
    sc = reset()
    glass = mat("glass", (0.015, 0.015, 0.017), rough=0.45)
    box((3.4, 3.4, 0.2), (0, 0, -0.1), glass, bevel=0.3)
    on = mat("on", (1, 0.5, 0.15), emit=(1, 0.42, 0.1), strength=18)
    w, l, t = 0.07, 0.36, 0.02
    for cx in (-0.32, 0.32):
        # 0 は g 以外の6本
        for (x, y, rot) in [(0, 0.44, 0), (0.22, 0.22, 90), (0.22, -0.22, 90), (0, -0.44, 0), (-0.22, -0.22, 90), (-0.22, 0.22, 90)]:
            box((l, w, t), (cx + x, y, 0.012), on, rot_z=math.radians(rot), bevel=0.02)
    camera(z=3.4, lens=62)
    area_light((-1.5, 2, 3), 2, 120)
    render(sc)


# ---------------------------------------------------------------- アナログ案


def face_studio():
    """1 スタジオ実物：黒い文字盤、盛り上がった白い点、アルミの縁"""
    sc = reset()
    alu = mat("alu", (0.75, 0.76, 0.78), metal=1, rough=0.28, aniso=0.5)
    ring(1.08, 0.98, 0.14, 0.03, alu, bevel=0.03)
    dial = mat("dial", (0.012, 0.012, 0.013), rough=0.7)
    cyl(0.99, 0.04, -0.02, dial, name="dial")
    white = mat("w", (0.92, 0.92, 0.9), rough=0.4)
    lit = mat("lit", (1, 0.3, 0.12), emit=(1, 0.25, 0.08), strength=22)
    for i in range(60):
        a = math.radians(i * 6)
        sphere(0.022, (0.9 * math.sin(a), 0.9 * math.cos(a), 0.01), lit if i <= S else mat("off", (0.12, 0.05, 0.04), rough=0.5))
    for i in range(12):
        a = math.radians(i * 30)
        box((0.035, 0.14, 0.02), (0.74 * math.sin(a), 0.74 * math.cos(a), 0.01), white, rot_z=-a, bevel=0.006)
    h, mi, s = hand_angles()
    hand(0.48, 0.08, 0.055, 0.03, h, white)
    hand(0.7, 0.08, 0.04, 0.05, mi, white)
    cyl(0.05, 0.04, 0.07, white, name="cap")
    camera(z=5.1, lens=70)
    area_light((-1.5, 2, 3), 2.5, 240)
    area_light((2, -1, 2), 2, 60)
    render(sc)


def face_steel():
    """2 金属の腕時計：放射状に磨いた鋼の文字盤、植字の目盛り、赤い秒針"""
    sc = reset()
    steel = mat("steel", (0.3, 0.32, 0.35), metal=1, rough=0.5)
    ring(1.08, 0.98, 0.16, 0.04, mat("bezel", (0.86, 0.87, 0.9), metal=1, rough=0.12), bevel=0.04)
    d = cyl(0.99, 0.04, -0.02, steel, name="dial")
    # 放射状の磨き目：異方性の向きを円周方向にする
    nt = steel.node_tree
    polish = mat("polish", (0.92, 0.93, 0.95), metal=1, rough=0.2)
    for i in range(12):
        a = math.radians(i * 30)
        wide = 0.07 if i % 3 == 0 else 0.04
        box((wide, 0.17, 0.035), (0.76 * math.sin(a), 0.76 * math.cos(a), 0.02), polish, rot_z=-a, bevel=0.01)
    dark = mat("dark", (0.04, 0.045, 0.05), metal=0.6, rough=0.3)
    for i in range(60):
        if i % 5:
            a = math.radians(i * 6)
            box((0.008, 0.04, 0.004), (0.93 * math.sin(a), 0.93 * math.cos(a), 0.002), dark, rot_z=-a)
    h, mi, s = hand_angles()
    hand(0.5, 0.06, 0.06, 0.04, h, polish, thick=0.02)
    hand(0.76, 0.06, 0.045, 0.06, mi, polish, thick=0.02)
    red = mat("red", (0.85, 0.06, 0.03), rough=0.3, coat=1)
    hand(0.88, 0.22, 0.016, 0.08, s, red, thick=0.012)
    cyl(0.045, 0.04, 0.09, red, name="cap")
    camera(z=5.1, lens=70)
    area_light((-1.8, 2.2, 3), 2.5, 300)
    area_light((2, -1.4, 1.6), 3, 90)
    render(sc)


def face_glass():
    """3 ガラスと光：すりガラスの奥で光る目盛り、時計の針は影で浮く"""
    sc = reset()
    back = mat("back", (0.015, 0.02, 0.025), rough=0.6)
    cyl(1.05, 0.06, -0.06, back, name="back")
    glow = mat("glow", (0.5, 0.9, 1), emit=(0.35, 0.85, 1), strength=9)
    for i in range(60):
        a = math.radians(i * 6)
        big = i % 5 == 0
        box((0.012 if not big else 0.022, 0.07 if not big else 0.13, 0.01), (0.86 * math.sin(a), 0.86 * math.cos(a), -0.025), glow if i <= S or big else mat("dim", (0.05, 0.08, 0.1), rough=0.5), rot_z=-a)
    frost = mat("frost", (0.9, 0.95, 1), rough=0.35, trans=1)
    cyl(1.02, 0.03, 0.0, frost, name="glass")
    ring(1.08, 1.0, 0.12, 0.0, mat("frame", (0.05, 0.05, 0.055), metal=0.8, rough=0.35), bevel=0.02)
    white = mat("w", (0.95, 0.96, 0.97), rough=0.3)
    h, mi, s = hand_angles()
    hand(0.48, 0.06, 0.05, 0.04, h, white, thick=0.016)
    hand(0.72, 0.06, 0.035, 0.06, mi, white, thick=0.016)
    cyl(0.04, 0.03, 0.08, white, name="cap")
    camera(z=5.1, lens=70)
    area_light((-1.5, 2, 3), 2, 120)
    render(sc)


def render(sc):
    sc.render.filepath = OUT
    sc.render.image_settings.file_format = "PNG"
    bpy.ops.render.render(write_still=True)


{"logo_dots": logo_dots, "logo_hand": logo_hand, "logo_seg": logo_seg,
 "face_studio": face_studio, "face_steel": face_steel, "face_glass": face_glass}[SCENE]()
