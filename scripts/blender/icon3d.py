# アプリアイコンの立体の案。使い方: blender -b -P icon3d.py -- <J|K|L> <出力.png> <大きさ> <サンプル数>
import bpy, math, sys
from mathutils import Vector
kind, out, size, samples = sys.argv[sys.argv.index('--')+1:]
bpy.ops.wm.read_factory_settings(use_empty=True)
sc = bpy.context.scene
sc.render.engine = 'CYCLES'; sc.cycles.device = 'CPU'
sc.cycles.samples = int(samples); sc.cycles.use_denoising = True
sc.cycles.max_bounces = 16; sc.cycles.transmission_bounces = 16; sc.cycles.caustics_refractive = True
sc.render.resolution_x = sc.render.resolution_y = int(size)
sc.render.filepath = out; sc.render.image_settings.file_format = 'PNG'; sc.render.image_settings.color_mode = 'RGB'
sc.view_settings.view_transform = 'AgX'
w = bpy.data.worlds.new('w'); sc.world = w; w.use_nodes = True
def world(c, s):
    n = w.node_tree.nodes['Background']; n.inputs[0].default_value = (*c, 1); n.inputs[1].default_value = s
def lin(h):
    v = [int(h[i:i+2], 16)/255 for i in (1, 3, 5)]
    return tuple(x/12.92 if x <= .04045 else ((x+.055)/1.055)**2.4 for x in v)
def mat(name, color, rough=.5, metal=0, trans=0, emit=0, ior=1.5, coat=0):
    m = bpy.data.materials.new(name); m.use_nodes = True
    p = m.node_tree.nodes['Principled BSDF'].inputs
    p['Base Color'].default_value = (*color, 1); p['Roughness'].default_value = rough; p['Metallic'].default_value = metal
    p['Transmission Weight'].default_value = trans; p['IOR'].default_value = ior; p['Coat Weight'].default_value = coat
    if emit: p['Emission Color'].default_value = (*color, 1); p['Emission Strength'].default_value = emit
    return m
def use(o, m): o.data.materials.clear(); o.data.materials.append(m); return o
def smooth(o):
    for p in o.data.polygons: p.use_smooth = True
def bevel(o, width, seg=6):
    b = o.modifiers.new('b', 'BEVEL'); b.width = width; b.segments = seg; b.limit_method = 'ANGLE'; b.angle_limit = math.radians(40)
    o.modifiers.new('n', 'WEIGHTED_NORMAL')
    smooth(o)
def box(loc, dim):
    bpy.ops.mesh.primitive_cube_add(size=1, location=loc); o = bpy.context.object; o.scale = dim
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True); return o
def cyl(r, d, z, v=256):
    bpy.ops.mesh.primitive_cylinder_add(radius=r, depth=d, location=(0, 0, z), vertices=v); return bpy.context.object
def cut(a, b):
    m = a.modifiers.new('c', 'BOOLEAN'); m.object = b; m.operation = 'DIFFERENCE'; m.solver = 'EXACT'
    bpy.context.view_layer.objects.active = a; bpy.ops.object.modifier_apply(modifier='c'); bpy.data.objects.remove(b)
def area(loc, target, sx, sy, power, color=(1, 1, 1)):
    d = bpy.data.lights.new('a', 'AREA'); d.shape = 'RECTANGLE'; d.size = sx; d.size_y = sy; d.energy = power; d.color = color
    o = bpy.data.objects.new('a', d); sc.collection.objects.link(o); o.location = loc
    o.rotation_euler = (Vector(target)-Vector(loc)).to_track_quat('-Z', 'Y').to_euler(); return o
def cam(loc, target, scale):
    d = bpy.data.cameras.new('c'); d.type = 'ORTHO'; d.ortho_scale = scale
    o = bpy.data.objects.new('c', d); sc.collection.objects.link(o); o.location = loc
    o.rotation_euler = (Vector(target)-Vector(loc)).to_track_quat('-Z', 'Y').to_euler(); sc.camera = o

sc.view_settings.look = 'AgX - Medium High Contrast'
if kind == 'J':
    # 光の隙間：高級腕時計のように放射状に磨いた深い緑の文字盤。真上だけ細く開いて、奥の光がもれる
    world((.5, .8, .75), .45)
    m = mat('dial', lin('#0E7A5A'), .34, 1); nt = m.node_tree; p = nt.nodes['Principled BSDF']
    t = nt.nodes.new('ShaderNodeTangent'); t.direction_type = 'RADIAL'; t.axis = 'Z'
    p.inputs['Anisotropic'].default_value = .93; nt.links.new(t.outputs[0], p.inputs['Tangent'])
    p.inputs['Coat Weight'].default_value = .5; p.inputs['Coat Roughness'].default_value = .08
    plate = cyl(3, .4, -.2, 512); cut(plate, box((0, .47, -.2), (.13, .80, 1))); bevel(plate, .022, 5); use(plate, m)
    use(box((0, .47, -.13), (.13, .80, .02)), mat('light', (1, .97, .88), emit=14))
    area((-3, 0, 2.4), (0, 0, 0), 1.3, 1.3, 260, (.9, 1, .97)); area((3, 0, 2.4), (0, 0, 0), 1.3, 1.3, 260, (.9, 1, .97))
    cam((0, 0, 6), (0, 0, 0), 2.2)
elif kind[0] == 'K':
    # 日時計：石の皿に刃が 1 枚。影が真上の刻みにぴたりと届く。K1 白、K2 緑（針の色は地に合わせる）
    base, fincol, amb, sun = {'K1': ('#FFF6EA', '#FF1E0E', .30, 6.2), 'K2': ('#12A074', '#FFF3DC', .55, 7.5)}[kind]
    sc.view_settings.view_transform = 'Khronos PBR Neutral'; sc.view_settings.look = 'None'
    world((.30, .46, 1), amb)
    stone = mat('stone', lin(base), .62)
    slab = box((0, 0, -.5), (8, 8, 1)); cut(slab, cyl(.80, .40, 0, 512)); cut(slab, box((0, .84, 0), (.17, .22, .2))); bevel(slab, .03, 8); use(slab, stone)
    fin = box((0, -.27, .05), (.17, .42, .50)); bevel(fin, .022); use(fin, mat('fin', lin(fincol), .3, coat=.6))
    d = bpy.data.lights.new('sun', 'SUN'); d.energy = sun; d.angle = math.radians(.7); d.color = (1, .90, .74)
    o = bpy.data.objects.new('sun', d); sc.collection.objects.link(o)
    o.rotation_euler = Vector((0, .9, -.44)).to_track_quat('-Z', 'Y').to_euler()
    cam((0, .04, 6), (0, .04, 0), 2.16)
elif kind == 'B':
    # 切れ目のある輪：白い磁器の太い輪が真上だけ開いていて、そこに光の玉が 1 つ
    sc.view_settings.view_transform = 'Khronos PBR Neutral'; sc.view_settings.look = 'None'
    world((.5, .62, 1), .35)
    use(box((0, 0, -.5), (8, 8, .6)), mat('floor', lin('#1B2230'), .45))
    ring = cyl(.76, .34, -.03, 512); cut(ring, cyl(.44, 1, 0, 512)); cut(ring, box((0, .62, 0), (.36, .6, 1)))
    bevel(ring, .13, 14); use(ring, mat('ring', lin('#F4F1EA'), .3, coat=.5))
    bpy.ops.mesh.primitive_uv_sphere_add(segments=96, ring_count=48, radius=.125, location=(0, .60, 0)); o = bpy.context.object; smooth(o)
    use(o, mat('ball', lin('#FF1E0E'), .25, emit=1.1, coat=.6))
    area((-2, 2.4, 3), (0, 0, 0), 1.6, 1.0, 130); area((2.4, -2, 2.2), (0, 0, 0), .6, 1.8, 25, (.7, .8, 1))
    cam((0, 0, 6), (0, 0, 0), 2.16)
elif kind[0] in 'MN':
    # B の輪に日時計を重ねる。
    # M 影の針：輪の中に立てた赤い針の影が、真上の切れ目をぴったり通り抜ける
    # N 光の針：真上からの光が切れ目を通り、輪の影の中に 1 本の光の針を落とす。中心に赤い点
    ground, ringcol, amb, sun = {'1': ('#F3E9DC', '#FFFFFF', .30, 6.0), '2': ('#34478A', '#FFF7EA', .40, 7.5)}[kind[1]]
    sc.view_settings.view_transform = 'Khronos PBR Neutral'; sc.view_settings.look = 'None'
    world((.34, .48, 1), amb)
    use(box((0, 0, -.5), (12, 12, 1)), mat('ground', lin(ground), .7))
    h = .20 if kind[0] == 'M' else .26
    gap = .25 if kind[0] == 'M' else .20
    ring = cyl(.74, h, h/2, 512); cut(ring, cyl(.48, 1, h/2, 512)); cut(ring, box((0, .62, h/2), (gap, .6, 1)))
    bevel(ring, .035, 8); use(ring, mat('ring', lin(ringcol), .42, coat=.25))
    red = mat('red', lin('#EE1206'), .34, coat=.3)
    d = bpy.data.lights.new('sun', 'SUN'); d.energy = sun; d.angle = math.radians(.7); d.color = (1, .91, .77)
    o = bpy.data.objects.new('sun', d); sc.collection.objects.link(o)
    if kind[0] == 'M':
        fin = box((0, -.17, .245), (.16, .36, .49)); bevel(fin, .02); use(fin, red); ray = (0, .9, -.62)
    else:
        hub = cyl(.085, .10, .05, 128); bevel(hub, .02); use(hub, red); ray = (0, -.9, -.40)
    o.rotation_euler = Vector(ray).to_track_quat('-Z', 'Y').to_euler()
    # 影も入れた全体が、枠の真ん中に来るようにする
    cam((0, .09, 6), (0, .09, 0), 2.2)
else:
    # ガラスのコロン：2 つのガラスの粒が、奥の地平線の光をそれぞれの中に映す
    world((.6, .8, 1), .35)
    m = bpy.data.materials.new('grad'); m.use_nodes = True; nt = m.node_tree; nt.nodes.clear()
    co = nt.nodes.new('ShaderNodeTexCoord'); sp = nt.nodes.new('ShaderNodeSeparateXYZ'); r = nt.nodes.new('ShaderNodeValToRGB')
    e = nt.nodes.new('ShaderNodeEmission'); ou = nt.nodes.new('ShaderNodeOutputMaterial'); e.inputs[1].default_value = 1.6
    el = r.color_ramp.elements; el[0].position = .30; el[0].color = (*lin('#00103A'), 1); el[1].position = .70; el[1].color = (*lin('#0029A8'), 1)
    for p, c in ((.44, '#0038B8'), (.495, '#8FF6FF'), (.505, '#FFFFFF'), (.53, '#19A0FF'), (.58, '#0048E0')): x = el.new(p); x.color = (*lin(c), 1)
    nt.links.new(co.outputs['Generated'], sp.inputs[0]); nt.links.new(sp.outputs[1], r.inputs[0]); nt.links.new(r.outputs[0], e.inputs[0]); nt.links.new(e.outputs[0], ou.inputs[0])
    use(box((0, 0, -1.5), (6, 6, .02)), m)
    g = mat('glass', (1, 1, 1), .0, trans=1, ior=1.5)
    lit = mat('lit', (1, 1, 1), .12, trans=.6, emit=.62, ior=1.45, coat=1)
    for y in (.51, -.51):
        bpy.ops.mesh.primitive_uv_sphere_add(segments=192, ring_count=96, radius=1, location=(0, y, 0)); o = bpy.context.object
        for v in o.data.vertices:
            c = v.co; k = (abs(c.x)**3.4+abs(c.y)**3.4+abs(c.z)**2.4)**(-1/3.2); v.co = (c.x*k*.42, c.y*k*.42, c.z*k*.27)
        smooth(o); use(o, lit if y > 0 else g)
    area((-1.4, 2.0, 3), (0, 0, 0), 2.4, 1.2, 60); area((2.2, -1.6, 2.6), (0, 0, 0), .9, 1.6, 20, (.8, .95, 1))
    cam((0, 0, 6), (0, 0, 0), 2.2)
bpy.ops.render.render(write_still=True)
