"""Renders Catacombs' art. Every model here is original and built from code.

blender -b --factory-startup -P art/build_art.py -- OUT_DIR STONE_JPG TITLE_TTF JOB [JOB...]
TITLE_TTF is a fixed-weight copy of the title font:
fonttools varLib.instancer --remove-overlaps fonts/GrenzeGotisch.ttf wght=700 -o title.ttf
One Blender unit is 10 game pixels; sprites are framed by game-pixel rectangles.
"""
import bpy, math, os, random, sys
import numpy as np
from mathutils import Vector

OUT, STONE, FONT, *JOBS = sys.argv[sys.argv.index("--") + 1:]
C = bpy.context
DRAFT = float(os.environ.get('DRAFT', 1))  # 0.3 renders small and rough, for a quick look


def lin(h):
    v = [int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)]
    return tuple(((c + .055) / 1.055) ** 2.4 if c > .04045 else c / 12.92 for c in v) + (1,)


def reset(samples=72, world=(.10, .13, .14), power=1.0, exposure=1.1):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    s = C.scene
    s.render.engine = 'CYCLES'
    s.cycles.samples = round(samples * DRAFT)
    s.cycles.use_denoising = True
    s.cycles.max_bounces = 6
    s.render.film_transparent = True
    s.render.image_settings.file_format = 'PNG'
    s.render.image_settings.color_mode = 'RGBA'
    try: s.view_settings.view_transform = 'AgX'; s.view_settings.look = 'AgX - Punchy'
    except TypeError: pass
    s.view_settings.exposure = exposure
    w = bpy.data.worlds.new("w"); s.world = w
    try: w.use_nodes = True
    except Exception: pass
    bg = next(n for n in w.node_tree.nodes if n.type == 'BACKGROUND')
    bg.inputs[0].default_value = (*world, 1); bg.inputs[1].default_value = power


def light(kind, loc, energy, color, size=4, at=(0, 0, 0)):
    d = bpy.data.lights.new("l", kind); d.energy = energy; d.color = color
    if kind == 'AREA': d.size = size
    else: d.shadow_soft_size = size
    o = bpy.data.objects.new("l", d); C.collection.objects.link(o); o.location = loc
    o.rotation_euler = (Vector(at) - Vector(loc)).to_track_quat('-Z', 'Y').to_euler()
    return o


def studio(k=1.0, r=8, at=(0, 0, 0)):
    a = Vector(at)
    light('AREA', a + Vector((-r * .5, -r * .8, r)), 34 * r * r * k * .16, (1, .86, .66), r * .7, at)
    light('AREA', a + Vector((r, -r * .3, r * .5)), 12 * r * r * k * .16, (.6, .85, 1), r * .5, at)
    light('AREA', a + Vector((0, -r, -r * .1)), 7 * r * r * k * .16, (1, .9, .8), r, at)


def shot(name, x0, x1, y0, y1, scale):
    """Orthographic render of a game-pixel rectangle (y points down)."""
    cam = bpy.data.objects.new("c", bpy.data.cameras.new("c")); C.collection.objects.link(cam)
    cam.data.type = 'ORTHO'
    w, h = x1 - x0, y1 - y0
    cam.data.ortho_scale = max(w, h) / 10
    cam.location = ((x0 + x1) / 20, -60, -(y0 + y1) / 20); cam.rotation_euler = (math.pi / 2, 0, 0)
    cam.data.clip_end = 300
    snap(name, cam, round(w * scale), round(h * scale))


def snap(name, cam, w, h):
    s = C.scene; s.camera = cam
    s.render.resolution_x, s.render.resolution_y, s.render.resolution_percentage = w, h, round(100 * DRAFT)
    s.render.filepath = os.path.join(OUT, name + ".png")
    bpy.ops.render.render(write_still=True); print("DONE", name, w, h, flush=True)


def pixels(name):
    """A finished picture as rows from the top."""
    im = bpy.data.images.load(os.path.join(OUT, name + ".png"), check_existing=False); w, h = im.size
    a = np.empty(w * h * 4, np.float32); im.pixels.foreach_get(a); bpy.data.images.remove(im); return a.reshape(h, w, 4)[::-1]


def store(name, a):
    h, w = a.shape[:2]; im = bpy.data.images.new(name, w, h, alpha=True); im.pixels.foreach_set(np.clip(a[::-1], 0, 1).astype(np.float32).ravel())
    im.filepath_raw = os.path.join(OUT, name + ".png"); im.file_format = 'PNG'; im.save(); bpy.data.images.remove(im); print("DONE", name, w, h, flush=True)


def mat(base, dark=None, rough=.5, metal=0, sss=0, bump=.2, scale=3.0, sheen=0, glow=0, coat=0, moss=None, stone=False):
    m = bpy.data.materials.new("m")
    try: m.use_nodes = True
    except Exception: pass
    nt = m.node_tree; N, L = nt.nodes, nt.links
    p = next(n for n in N if n.type == 'BSDF_PRINCIPLED')
    def put(k, v):
        if k in p.inputs: p.inputs[k].default_value = v
    put('Roughness', rough); put('Metallic', metal); put('Coat Weight', coat)
    if sss: put('Subsurface Weight', sss); put('Subsurface Radius', (1, .45, .18)); put('Subsurface Scale', .5)
    if sheen: put('Sheen Weight', sheen); put('Sheen Roughness', .4)
    if glow: put('Emission Color', lin(base)); put('Emission Strength', glow)
    co = N.new('ShaderNodeTexCoord')
    no = N.new('ShaderNodeTexNoise'); no.inputs['Scale'].default_value = scale; no.inputs['Detail'].default_value = 8
    L.new(co.outputs['Object'], no.inputs['Vector'])
    ra = N.new('ShaderNodeValToRGB'); ra.color_ramp.elements[0].position = .18; ra.color_ramp.elements[1].position = .72
    ra.color_ramp.elements[0].color = lin(dark or base); ra.color_ramp.elements[1].color = lin(base)
    L.new(no.outputs[0], ra.inputs[0]); col = ra.outputs[0]; height = no.outputs[0]
    if stone:
        im = N.new('ShaderNodeTexImage'); im.image = bpy.data.images.load(STONE, check_existing=True)
        im.image.colorspace_settings.name = 'Non-Color'; im.projection = 'BOX'; im.projection_blend = .2
        mp = N.new('ShaderNodeMapping'); mp.inputs['Scale'].default_value = (.045,) * 3; mp.inputs['Location'].default_value = (.13, .3, .06)
        L.new(co.outputs['Object'], mp.inputs[0]); L.new(mp.outputs[0], im.inputs[0])
        mu = N.new('ShaderNodeVectorMath'); mu.operation = 'MULTIPLY'
        L.new(col, mu.inputs[0]); L.new(im.outputs[0], mu.inputs[1])
        sc = N.new('ShaderNodeVectorMath'); sc.operation = 'SCALE'; sc.inputs['Scale'].default_value = 2.0
        L.new(mu.outputs[0], sc.inputs[0]); col = sc.outputs[0]; height = im.outputs[0]
    if moss:
        ge = N.new('ShaderNodeNewGeometry'); sp = N.new('ShaderNodeSeparateXYZ'); L.new(ge.outputs['Normal'], sp.inputs[0])
        n2 = N.new('ShaderNodeTexNoise'); n2.inputs['Scale'].default_value = 1.1; L.new(co.outputs['Object'], n2.inputs['Vector'])
        ad = N.new('ShaderNodeMath'); ad.operation = 'MULTIPLY_ADD'; ad.inputs[1].default_value = 1.6; ad.inputs[2].default_value = -.85
        L.new(n2.outputs[0], ad.inputs[0])
        a2 = N.new('ShaderNodeMath'); a2.operation = 'ADD'; L.new(ad.outputs[0], a2.inputs[0]); L.new(sp.outputs['Z'], a2.inputs[1])
        r2 = N.new('ShaderNodeValToRGB'); r2.color_ramp.elements[0].position = .25; r2.color_ramp.elements[1].position = .6; L.new(a2.outputs[0], r2.inputs[0])
        inv = N.new('ShaderNodeVectorMath'); inv.operation = 'SUBTRACT'; inv.inputs[0].default_value = (1, 1, 1); L.new(r2.outputs[0], inv.inputs[1])
        k1 = N.new('ShaderNodeVectorMath'); k1.operation = 'MULTIPLY'; L.new(col, k1.inputs[0]); L.new(inv.outputs[0], k1.inputs[1])
        k2 = N.new('ShaderNodeVectorMath'); k2.operation = 'MULTIPLY'; k2.inputs[0].default_value = lin(moss)[:3]; L.new(r2.outputs[0], k2.inputs[1])
        k3 = N.new('ShaderNodeVectorMath'); k3.operation = 'ADD'; L.new(k1.outputs[0], k3.inputs[0]); L.new(k2.outputs[0], k3.inputs[1]); col = k3.outputs[0]
    L.new(col, p.inputs['Base Color'])
    bu = N.new('ShaderNodeBump'); bu.inputs['Strength'].default_value = bump; bu.inputs['Distance'].default_value = .12
    L.new(height, bu.inputs['Height']); L.new(bu.outputs[0], p.inputs['Normal'])
    return m


def obj(name, verts, faces, m, smooth=True):
    me = bpy.data.meshes.new(name); me.from_pydata([tuple(v) for v in verts], [], faces); me.validate(); me.update()
    o = bpy.data.objects.new(name, me); C.collection.objects.link(o); me.materials.append(m)
    if smooth: me.polygons.foreach_set('use_smooth', [True] * len(me.polygons))
    return o


def lathe(profile, m, at=(0, 0, 0), n=64, warp=None, axis='z'):
    """profile: [(radius, height)]. warp(angle, t) scales the radius."""
    vs, fs = [], []
    for j, (r, z) in enumerate(profile):
        for i in range(n):
            a = math.tau * i / n; k = r * (warp(a, j / (len(profile) - 1)) if warp else 1)
            v = (math.cos(a) * k, math.sin(a) * k, z)
            vs.append(v if axis == 'z' else (z, v[0], v[1]))
    for j in range(len(profile) - 1):
        for i in range(n):
            q = (j * n + i, j * n + (i + 1) % n, (j + 1) * n + (i + 1) % n, (j + 1) * n + i)
            fs.append(q if axis == 'z' else q)
    fs += [tuple(range(n))[::-1], tuple(range((len(profile) - 1) * n, len(profile) * n))]
    o = obj("lathe", vs, fs, m); o.location = at
    if n <= 72:  # round off the coarse profile
        sub = o.modifiers.new("s", 'SUBSURF'); sub.levels = sub.render_levels = 2
    return o


def box(size, at, m, bevel=.08, rot=(0, 0, 0)):
    x, y, z = (s / 2 for s in size)
    v = [(a, b, c) for a in (-x, x) for b in (-y, y) for c in (-z, z)]
    o = obj("box", v, [(0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)], m, False)
    o.location = at; o.rotation_euler = rot
    b = o.modifiers.new("b", 'BEVEL'); b.width = bevel; b.segments = 3
    return o


def ball(r, at, m, squash=(1, 1, 1)):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=40, ring_count=24, radius=r, location=at)
    o = C.object; o.scale = squash; o.data.materials.append(m)
    o.data.polygons.foreach_set('use_smooth', [True] * len(o.data.polygons)); return o


def rod(a, b, r, m):
    a, b = Vector(a), Vector(b); d = b - a
    o = lathe([(r * .7, 0), (r, r * .3), (r, d.length - r * .3), (r * .7, d.length)], m, a, 24)
    o.rotation_mode = 'QUATERNION'; o.rotation_quaternion = d.to_track_quat('Z', 'Y'); return o


def melt(objs, voxel=.05, smooth=8):
    """Fuses overlapping parts into one soft surface."""
    bpy.ops.object.select_all(action='DESELECT')
    for o in objs: o.select_set(True)
    C.view_layer.objects.active = objs[0]
    bpy.ops.object.convert(target='MESH'); bpy.ops.object.join()
    o = C.object
    r = o.modifiers.new("r", 'REMESH'); r.mode = 'VOXEL'; r.voxel_size = voxel; r.use_smooth_shade = True
    s = o.modifiers.new("s", 'SMOOTH'); s.iterations = smooth; s.factor = .5
    return o


# --- shared parts ----------------------------------------------------------

WAX = lambda: mat('f3dfb4', 'e2c28a', .38, sss=.55, bump=.10, scale=2.0, coat=.25)
IRON = lambda: mat('8d9896', '4a5250', .42, 1, bump=.35, scale=4)
DARKIRON = lambda: mat('59625f', '2a302f', .5, 1, bump=.4, scale=4)
BRASS = lambda: mat('e0a347', '8a5420', .33, 1, bump=.22, scale=3)
WOOD = lambda: mat('8a5531', '4b2a16', .55, bump=.35, scale=5, coat=.2)
LEATHER = lambda: mat('74452a', '3b2115', .6, bump=.4, scale=6)
CLAY = lambda: mat('b8643c', '7d3c22', .65, bump=.35, scale=4)


def candle(r, h, at, m, drips, seed=1, wick=True):
    rnd = random.Random(seed)
    parts = [lathe([(r * .98, 0), (r, h * .1), (r * .98, h * .5), (r, h * .9), (r * 1.03, h * .97), (r * .97, h), (r * .8, h - r * .10), (r * .1, h - r * .16)], m, at, 64,
                   lambda a, t: 1 + .012 * math.sin(3 * a + seed) + .01 * math.sin(7 * a))]
    for a, l, w in drips:
        x, y = at[0] + math.cos(a) * r * .97, at[1] + math.sin(a) * r * .97
        parts.append(rod((x, y, at[2] + h - r * .02), (x, y, at[2] + h - l), w, m))
        parts.append(ball(w * 1.28, (x, y, at[2] + h - l), m, (1, 1, 1.25)))
    o = melt(parts, r * .035, 6)
    if wick:
        rod((at[0], at[1], at[2] + h - r * .2), (at[0] + r * .03, at[1], at[2] + h + r * .3), r * .06, mat('20140f', '0a0605', .9))
    return o


def eyes(at, r, k, y):
    ink = mat('0c0707', '050303', .18, coat=1)
    for dx in (0, 1):
        o = ball(1, (at[0] + dx * r * .68, y(at[0] + dx * r * .68), at[2]), ink, (k, k * .55, k * 2.4))
        ball(k * .34, (o.location.x + k * .22, o.location.y - k * .5, at[2] + k * 1.0), mat('ffb13d', rough=.4, glow=5))


def gun(kind, at=(0, 0, 0), k=1.0):
    """Side view, grip near the origin, barrel along +x. Matches the hitbox-free sprite frame."""
    before = set(bpy.data.objects)
    iron, dark, brass, wood = IRON(), DARKIRON(), BRASS(), WOOD()
    X = lambda p, m, **a: lathe([(r, z) for z, r in p], m, axis='x', n=40, **a)
    if kind == 'nailer':
        box((2.3, .95, .95), (1.35, 0, .02), wood, .16); box((2.0, 1.02, .28), (1.4, 0, .48), brass, .06)
        X([(2.4, .3), (2.5, .42), (2.7, .42), (2.75, .27), (3.7, .25), (3.75, .33), (3.95, .33), (3.95, .15)], iron)
        box((.62, .6, 1.25), (1.75, 0, -.95), dark, .1, (0, .12, 0)); box((.5, .55, 1.0), (.5, 0, -.8), wood, .14, (0, .3, 0))
        for x in (.6, 1.35, 2.1): ball(.1, (x, -.5, .05), brass)
        for i in range(3): rod((1.62 + i * .16, -.34, -.5), (1.60 + i * .16, -.34, -1.35), .05, iron)
    elif kind == 'scatter':
        box((2.0, .8, .75), (.2, 0, -.1), wood, .22, (0, .12, 0))
        bone = mat('e3d2a6', 'a88c5c', .5, sss=.2, bump=.3, scale=4)
        X([(1.1, .3), (1.2, .45), (2.0, .45), (2.7, .6), (3.3, .92), (3.45, .98), (3.4, .82), (2.6, .45)], bone)
        for x, r in ((1.25, .5), (2.1, .52), (2.75, .68)): X([(x - .1, r * .9), (x - .08, r), (x + .08, r), (x + .1, r * .9)], dark)
        box((.3, .3, .5), (1.0, 0, .5), brass, .06, (0, -.4, 0))
    elif kind == 'taper':
        box((2.4, .6, .75), (.1, 0, -.15), wood, .2, (0, .08, 0))
        X([(1.0, .25), (1.1, .34), (1.4, .34), (1.45, .2), (4.9, .17), (4.95, .26), (5.25, .26), (5.25, .1)], WAX())
        for x in (1.3, 2.6, 3.9): X([(x - .09, .22), (x - .07, .3), (x + .07, .3), (x + .09, .22)], brass)
        lathe([(.24, 0), (.3, .06), (.3, .2), (.22, .26)], brass, (1.25, 0, .3))
        ball(.3, (1.25, 0, .82), mat('ffb13d', 'ff8a20', .1, glow=2.2, coat=1)); box((.4, .45, .75), (.55, 0, -.7), dark, .1, (0, .25, 0))
    elif kind == 'bellows':
        lea = mat('9c3350', '57182c', .55, bump=.35, scale=6, sheen=.3)
        for i in range(7):
            t = i / 6; h = 2.2 * (1 - t) + .75 * t; x = -.5 + t * 2.1
            box((.24, .95 - .3 * t, h), (x, 0, 0), lea, .1); 
            if i < 6: box((.16, .8 - .3 * t, h * .86), (x + .17, 0, 0), dark, .04)
        box((.2, 1.1, 2.4), (-.72, 0, 0), wood, .08); X([(1.6, .45), (1.8, .42), (2.1, .28), (3.3, .22), (3.4, .33), (3.65, .36), (3.65, .18)], brass)
    elif kind == 'urn':
        box((1.7, .7, .6), (-.2, 0, -.2), wood, .2, (0, .15, 0))
        X([(.2, .3), (.4, .8), (.9, 1.08), (1.5, 1.0), (1.9, .7), (2.1, .62), (2.9, .68), (3.3, .9), (3.55, .95), (3.5, .75), (2.6, .5)], CLAY())
        for x, r in ((.95, 1.12), (2.0, .7), (3.42, 1.0)): X([(x - .13, r * .95), (x - .1, r), (x + .1, r), (x + .13, r * .95)], brass)
    elif kind == 'pot':
        c = CLAY()
        lathe([(.3, -1.0), (.75, -.9), (1.05, -.4), (1.0, .1), (.6, .5), (.5, .62), (.7, .8), (.72, .95), (.55, .95), (.4, .7)], c, (1.4, 0, -.2))
        lathe([(.8, 0), (.84, .05), (.84, .13), (.8, .18)], mat('d9c08a', '8d6e3e', .8, bump=.6, scale=9), (1.4, 0, .18)); rod((1.4, 0, .5), (1.5, 0, 1.25), .1, mat('d9c08a', '6d5230', .9))
    elif kind == 'snuffer':  # the bell on a rod that puts candles out
        X([(-1.1, .1), (-1.0, .24), (-.8, .26), (1.0, .2), (1.15, .3), (1.3, .3), (1.35, .1)], wood)
        rod((1.1, 0, 0), (4.4, 0, 0), .14, iron)
        for x, r in ((-.95, .3), (1.2, .36), (4.32, .27)): X([(x - .1, r * .9), (x - .07, r), (x + .07, r), (x + .1, r * .9)], brass)
        lathe([(.1, .75), (.3, .7), (.42, .4), (.55, -.2), (.85, -.85), (.95, -.95), (.86, -.95), (.5, -.3), (.3, .3)], brass, (4.6, 0, -.2))
        lathe([(.88, -.92), (.99, -.95), (1.0, -1.08), (.88, -1.1)], dark, (4.6, 0, -.2))
    new = [o for o in bpy.data.objects if o not in before]
    e = bpy.data.objects.new("gun", None); C.collection.objects.link(e)
    for o in new: o.parent = e
    e.location = at; e.scale = (k,) * 3
    return e


def arch(r, zc, z0, depth, stone_m, wide, blocks=13):
    """An arched recess: lining, back wall and a ring of separate cut stones."""
    n = 40; path = [(-r, z0)] + [(math.cos(math.pi - math.pi * i / n) * r, zc + math.sin(math.pi * i / n) * r) for i in range(n + 1)] + [(r, z0)]
    v = [(x, y, z) for x, z in path for y in (0, depth)]; m = len(path)
    obj("lining", v, [(2 * i, 2 * i + 1, 2 * i + 3, 2 * i + 2) for i in range(m - 1)] + [tuple(2 * i + 1 for i in range(m))], stone_m, False)
    box((2 * r, depth, .4), (0, depth / 2, z0 - .2), stone_m, .02)
    o2 = r + wide * .9
    outer = [(-o2, z0)] + [(math.cos(math.pi - math.pi * i / n) * o2, zc + math.sin(math.pi * i / n) * o2) for i in range(n + 1)] + [(o2, z0)]
    y = wide * .02; k = len(path)
    obj("mortar", [(x, y, z) for x, z in path] + [(x, y, z) for x, z in outer], [(i, i + 1, k + i + 1, k + i) for i in range(k - 1)], mat('4d5a54', '2f3a36', .95, bump=.5, scale=5), False)
    rnd = random.Random(4)
    for i in range(blocks):
        a0, a1 = math.pi * i / blocks + .012, math.pi * (i + 1) / blocks - .012
        out = wide * rnd.uniform(.94, 1.06); d = rnd.uniform(-.12, .06) * wide
        ps = [(rr, a) for rr, aa in ((r, (a0, (a0 + a1) / 2, a1)), (r + out, (a1, (a0 + a1) / 2, a0))) for a in aa]
        P = [(math.cos(a) * rr, zc + math.sin(a) * rr) for rr, a in ps]
        o = obj("v", [(x, -wide * .35 + d, z) for x, z in P] + [(x, wide, z) for x, z in P],
                [tuple(range(6)), tuple(range(11, 5, -1))] + [(j, j + 6, (j + 1) % 6 + 6, (j + 1) % 6) for j in range(6)], stone_m, False)
        b = o.modifiers.new("b", 'BEVEL'); b.width = wide * .07; b.segments = 3
    h = (zc - z0); k = max(1, round(h / (wide * 1.7)))
    for s in (-1, 1):
        for i in range(k):
            w = wide * rnd.uniform(.95, 1.08)
            box((w, wide * 1.35, h / k - .03 * wide), (s * (r + w / 2), wide * .32 + rnd.uniform(-.1, .06) * wide, z0 + (i + .5) * h / k), stone_m, wide * .07)


# --- masonry -------------------------------------------------------------------

# Single stones in the photo, as pixel boxes, so no painted joint lands on a modelled block.
PATCHES = [(80, 12, 230, 96), (252, 12, 388, 96), (152, 114, 334, 200), (18, 216, 184, 304), (302, 216, 480, 304), (8, 324, 150, 408), (170, 324, 374, 408), (344, 426, 500, 504)]


class Masonry:
    """Rounded, slightly uneven blocks gathered into one mesh."""

    def __init__(self, seed):
        self.v, self.f, self.uv, self.tone, self.rnd = [], [], [], [], random.Random(seed)

    def block(self, x0, x1, z0, z1, y, r, deep, tone, curve=None):
        rnd = self.rnd; w, h = x1 - x0, z1 - z0; r = min(r, w * .45, h * .45)
        def stops(n):
            edge = [0, 0, .12 * r, .35 * r, .65 * r, r]; k = max(1, round((n - 2 * r) / (r * 2.5)))
            return edge + [r + (n - 2 * r) * i / k for i in range(1, k)] + [n - e for e in edge[::-1]]
        xs, zs = stops(w), stops(h); px, py, qx, qy = rnd.choice(PATCHES)
        sw, sh = (min(qx - px, w * 11), min(qy - py, h * 11)) if w > 4 else (qx - px, qy - py); u0, v0 = rnd.uniform(px, qx - sw), rnd.uniform(py, qy - sh)
        ph = [rnd.uniform(0, 7) for _ in range(6)]; tilt = rnd.uniform(-.02, .02), rnd.uniform(-.02, .02); base = len(self.v); flip = rnd.random() < .5
        for j, dz in enumerate(zs):
            for i, dx in enumerate(xs):
                a = max(0, r - dx) - max(0, r - (w - dx)); b = max(0, r - dz) - max(0, r - (h - dz)); q = math.hypot(a, b)
                k = r / q if q > r else 1; X, Z = dx + a - a * k, dz + b - b * k
                back = r - math.sqrt(max(0, r * r - min(q, r) ** 2)); worn = min(1, q / r)
                n = math.sin(X * 1.3 / r * .5 + ph[0]) * math.sin(Z * 1.1 / r * .5 + ph[1]) + .5 * math.sin(X / r + ph[2] + Z * .7 / r)
                X += worn * r * .16 * math.sin(Z * .9 / r + ph[3]) * (1 if a <= 0 else -1); Z += worn * r * .16 * math.sin(X * .8 / r + ph[4]) * (1 if b <= 0 else -1)
                Y = y + back * .8 + n * r * .13 + (X - w / 2) * tilt[0] + (Z - h / 2) * tilt[1]
                if i in (0, len(xs) - 1) or j in (0, len(zs) - 1): Y += deep
                self.v.append((x0 + X, Y + (curve(x0 + X) if curve else 0), z0 + Z)); t = dx / w
                self.uv.append(((u0 + (1 - t if flip else t) * sw) / 512, 1 - (v0 + dz / h * sh) / 512)); self.tone.append(tone)
        n = len(xs)
        for j in range(len(zs) - 1):
            for i in range(n - 1): c = base + j * n + i; self.f.append((c, c + 1, c + n + 1, c + n))

    def courses(self, x0, x1, z0, z1, high, long, y, r, deep, gap, tone=1, holes=(), curve=None):
        rows = max(1, round((z1 - z0) / high)); h = (z1 - z0) / rows
        for j in range(rows):
            a, b = z0 + j * h, z0 + (j + 1) * h
            cuts = sorted((p, q) for p, q, c, d in holes if c < b - .1 and d > a + .1 and p < x1 and q > x0); at = x0; spans = []
            for p, q in cuts: spans.append((at, p)); at = q
            for p, q in spans + [(at, x1)]:
                n = max(1, round((q - p) / long)); w = (q - p) / n
                if q - p < .5: continue
                # alternate courses break joint, as a mason would lay them
                xs = [p] + [p + (i + (.5 if j % 2 else 0)) * w + self.rnd.uniform(-.1, .1) * w for i in range(0 if j % 2 else 1, n)] + [q]
                for l, m in zip(xs, xs[1:]): self.block(l + gap / 2, m - gap / 2, a + gap / 2, b - gap / 2, y + self.rnd.uniform(-.12, .12) * r, r, deep, tone * self.rnd.uniform(.82, 1.12), curve)

    def done(self, m):
        o = obj("masonry", self.v, self.f, m); me = o.data
        lay = me.uv_layers.new(name="uv"); idx = np.empty(len(me.loops), np.int32); me.loops.foreach_get("vertex_index", idx)
        lay.data.foreach_set("uv", np.array(self.uv, np.float32)[idx].ravel())
        me.attributes.new("tone", 'FLOAT', 'POINT').data.foreach_set("value", self.tone); return o


def rock(tint, moss=0.0, size=1.0):
    """Photographed stone per block, with grime, and moss on upward faces."""
    m = bpy.data.materials.new("rock")
    try: m.use_nodes = True
    except Exception: pass
    nt = m.node_tree; N, L = nt.nodes, nt.links; p = next(n for n in N if n.type == 'BSDF_PRINCIPLED'); p.inputs['Roughness'].default_value = .82
    def math_(op, a, b=0.0, c=0.0):
        n = N.new('ShaderNodeMath'); n.operation = op
        for i, x in enumerate((a, b, c)):
            if isinstance(x, (int, float)): n.inputs[i].default_value = x
            else: L.new(x, n.inputs[i])
        return n.outputs[0]
    im = N.new('ShaderNodeTexImage'); im.image = bpy.data.images.load(STONE, check_existing=True); im.image.colorspace_settings.name = 'Non-Color'
    at = N.new('ShaderNodeAttribute'); at.attribute_name = "tone"; co = N.new('ShaderNodeTexCoord')
    def noise(scale, detail=6):
        n = N.new('ShaderNodeTexNoise'); n.inputs['Scale'].default_value = scale * size; n.inputs['Detail'].default_value = detail; L.new(co.outputs['Object'], n.inputs['Vector']); return n.outputs[0]
    grime = math_('MULTIPLY_ADD', noise(.09), 1.5, .25); grit = math_('MULTIPLY_ADD', noise(2.2), .5, .75)
    v = math_('MULTIPLY', math_('MULTIPLY', math_('MULTIPLY', im.outputs[0], at.outputs['Fac']), grime), math_('MULTIPLY', grit, 1.7))
    def scale(col, f):
        n = N.new('ShaderNodeVectorMath'); n.operation = 'SCALE'; n.inputs[0].default_value = lin(col)[:3]; L.new(f, n.inputs['Scale']); return n.outputs[0]
    col = scale(tint, v)
    if moss:
        ge = N.new('ShaderNodeNewGeometry'); sp = N.new('ShaderNodeSeparateXYZ'); L.new(ge.outputs['Normal'], sp.inputs[0])
        k = math_('MULTIPLY', math_('MULTIPLY_ADD', sp.outputs['Z'], 1.3, -.1), math_('MULTIPLY_ADD', noise(.35), 5.0, -2.3)); k = math_('MINIMUM', math_('MAXIMUM', k, 0.0), moss)
        a = N.new('ShaderNodeVectorMath'); a.operation = 'SCALE'; L.new(col, a.inputs[0]); L.new(math_('SUBTRACT', 1.0, k), a.inputs['Scale'])
        b = N.new('ShaderNodeVectorMath'); b.operation = 'ADD'; L.new(a.outputs[0], b.inputs[0]); L.new(scale('5f7d3a', math_('MULTIPLY', k, grit)), b.inputs[1]); col = b.outputs[0]
    L.new(col, p.inputs['Base Color'])
    bu = N.new('ShaderNodeBump'); bu.inputs['Strength'].default_value = .55; bu.inputs['Distance'].default_value = .22 / size
    L.new(math_('ADD', im.outputs[0], math_('MULTIPLY', noise(1.4, 8), .5)), bu.inputs['Height']); L.new(bu.outputs[0], p.inputs['Normal'])
    return m


def mortar(x0, x1, z0, z1, y, m, holes=(), curve=None):
    zs = sorted({z0, z1, *[c for h in holes for c in h[2:]]}); xs = sorted({x0, x1, *[c for h in holes for c in h[:2] if x0 < c < x1]})
    if curve: xs = [x0 + (x1 - x0) * i / 60 for i in range(61)]
    v, f = [], []
    for a, b in zip(zs, zs[1:]):
        for l, r in zip(xs, xs[1:]):
            if any(p <= l and r <= q and c <= a and b <= d for p, q, c, d in holes): continue
            n = len(v); g = curve or (lambda x: 0); v += [(l, y + g(l), a), (r, y + g(r), a), (r, y + g(r), b), (l, y + g(l), b)]; f.append((n, n + 1, n + 2, n + 3))
    obj("mortar", v, f, m, False)


def skull(x, z, y=1.2, r=1.05):
    b = mat('cdbd94', '7d6b47', .7, sss=.15, bump=.4, scale=4); melt([ball(r, (x, y, z + r), b, (1, 1.12, 1)), box((r * 1.15, r * .9, r * .8), (x, y - r * .5, z + r * .32), b, .2)], .05, 5)
    ink = mat('0b0806', '040302', 1)
    for s in (-.42, .42): ball(r * .3, (x + s * r, y - r * 1.03, z + r * .98), ink, (1, .6, 1.05))
    ball(r * .13, (x, y - r * 1.12, z + r * .56), ink, (.8, .6, 1.4))
    for i in range(5): box((r * .035, r * .1, r * .3), (x + (i - 2) * r * .2, y - r * .97, z + r * .12), ink, .01)


def spandrel(r, zc, z0, half, top, y, m):
    """Flat panel around an arch of radius r, out to a square opening."""
    line = [(-half, z0), (-r, z0)] + [(math.cos(math.pi - math.pi * i / 24) * r, zc + math.sin(math.pi * i / 24) * r) for i in range(25)] + [(r, z0), (half, z0)]; n = len(line)
    obj("spandrel", [(x, y, z) for x, z in line] + [(x, y, top) for x, z in line], [(i, i + 1, n + i + 1, n + i) for i in range(n - 1)], m, False)


def niche(stone):
    """An alcove filling an 11.2 x 14 opening, with its front at y = 0."""
    arch(4.5, 7.7, 0, 4, stone, .9, 9)
    spandrel(5.2, 7.7, 0, 5.7, 14.1, .2, stone)


def relic(name):
    """What an alcove holds, standing on z = 0."""
    if name == 'skulls':
        for x, z in ((-2.4, 0), (0, 0), (2.4, 0), (-1.2, 1.75), (1.25, 1.75)): skull(x, z)
    if name == 'urn':
        lathe([(1.2, 0), (1.35, .15), (1.3, .4), (2.2, 2.2), (2.35, 3.1), (2.0, 4.1), (1.15, 4.8), (1.05, 5.2), (1.5, 5.6), (1.5, 5.8), (.9, 5.9), (.7, 6.3), (.3, 6.5), (.05, 6.55)], mat('8a2440', '3d0c1b', .28, bump=.2, scale=3, coat=.8), (0, 1.6, 0))
        for z, r in ((3.1, 2.38), (.3, 1.37), (5.7, 1.53)): lathe([(r - .1, 0), (r, .05), (r, .2), (r - .1, .25)], BRASS(), (0, 1.6, z - .12))
    if name == 'bones':
        b = mat('cdbd94', '7d6b47', .7, sss=.15, bump=.4, scale=4); rnd = random.Random(2)
        for i in range(11):
            z = .4 + (i // 4) * .75; x = rnd.uniform(-.5, .5); y = .5 + (i % 4) * .75; t = rnd.uniform(-.18, .18)
            p, q = (-3.2 + x, y, z - t), (3.0 + x, y, z + t); rod(p, q, .24, b)
            for e in (p, q): ball(.36, (e[0], e[1], e[2] + .16), b); ball(.33, (e[0], e[1], e[2] - .16), b)
        skull(1.4, 2.3, 1.4, 1.0)


def stamp(build):
    """Builds something once, off stage, and returns a function that places copies."""
    before = set(bpy.data.objects); build(); col = bpy.data.collections.new("stamp")
    for o in set(bpy.data.objects) - before: col.objects.link(o); C.scene.collection.objects.unlink(o)
    def place(x, y, z):
        e = bpy.data.objects.new("copy", None); e.instance_type = 'COLLECTION'; e.instance_collection = col; e.location = (x, y, z); C.collection.objects.link(e)
    return place


# --- jobs --------------------------------------------------------------------

def wanderer(cloth):
    """The menu figure. Feet at z=0, about 9 units tall without the flame."""
    folds = lambda a, t: 1 + (.25 + .75 * t) * (.17 * abs(math.cos(5.5 * a + .6)) ** .7 - .11 + .03 * math.cos(17 * a + 3 * t))
    lathe([(1.15, 4.9), (1.45, 4.4), (1.7, 3.6), (1.95, 2.6), (2.25, 1.4), (2.6, .3), (2.75, -.6)], cloth, n=220, warp=folds)
    brass = BRASS()
    lathe([(1.2, 4.55), (1.7, 4.62), (1.95, 4.9), (1.75, 5.1), (1.3, 5.12)], brass, n=72, warp=lambda a, t: 1 + .015 * math.cos(24 * a))
    ball(.26, (0, -1.92, 4.86), mat('ffb13d', 'e0701c', .08, coat=1, glow=.6), (1, .6, 1))
    for i in range(12):
        a = math.tau * i / 12 + .26; ball(.09, (math.cos(a) * 1.93, math.sin(a) * 1.93, 4.9), brass)
    candle(1.35, 3.3, (0, 0, 4.95), WAX(), [(-2.6, 1.5, .2), (-2.05, .8, .16), (-1.2, .65, .15), (-.55, 1.9, .2), (-.1, 1.0, .17), (2.9, 1.2, .18), (1.4, 1.2, .2)], 3)
    eyes((-.32, 0, 6.65), 1.35, .19, lambda x: -math.sqrt(max(.01, 1.35 ** 2 - x * x)) + .02)
    lea, wood = LEATHER(), WOOD()
    for i in range(7): box((1.9 - .05 * (i % 2) * 5, 1.5, .32), (-2.15, .75, 1.75 + i * .4), lea, .13, (0, -.08, 0))
    for z in (1.5, 4.5): box((2.1, 1.7, .2), (-2.15 - (4.5 - z) * .03, .75, z), wood, .07, (0, -.08, 0))
    lathe([(.3, 0), (.34, .1), (.22, .5), (.4, 1.0), (.3, 1.0)], brass, (-2.3, .7, .45))
    g = gun('nailer', (-.95, -2.75, 2.35), .92); g.rotation_euler = (0, -.3, .1)
    w = WAX()
    for p, s in (((-.35, -3.0, 2.15), 1), ((1.0, -3.05, 2.62), 1)):
        melt([ball(.42, p, w)] + [ball(.17, (p[0] - .24 + i * .17, p[1] - .33, p[2] + .06 + .04 * (i % 2)), w, (1, 1, 1.35)) for i in range(4)], .03, 3)
    for s in (-1, 1): rod((s * 1.0, -.5, 4.15), (-.35 if s < 0 else 1.0, -2.75, 2.2 if s < 0 else 2.65), .42, cloth)


def menu_wall(holes=()):
    m = Masonry(12); m.courses(-26, 14, -2.2, 13.3, 1.55, 3.3, .3, .11, .5, .03, 1, holes); m.done(rock('5f716d', size=4.5))
    mortar(-26, 14, -2.2, 13.3, .36, mat('5b625c', '3f4642', .95, bump=.4, scale=2), holes)


def menu_shot(name, k=1):
    """2.4 times as wide as tall, with the alcove towards the right edge."""
    cam = bpy.data.objects.new("c", bpy.data.cameras.new("c")); C.collection.objects.link(cam)
    cam.data.lens = 80; cam.data.sensor_fit = 'VERTICAL'; cam.data.sensor_height = 24; cam.data.shift_x = -.749
    cam.location = (0, -38, 5.6); cam.rotation_euler = ((Vector((0, 0, 5.15)) - cam.location).to_track_quat('-Z', 'Y')).to_euler()
    snap(name, cam, round(2592 * k), round(1080 * k))
    from bpy_extras.object_utils import world_to_camera_view as w2c
    print("WICK", w2c(C.scene, cam, Vector((0, 0, 8.4))), flush=True)


def menu_scene():
    reset(100, (.02, .035, .04), exposure=1.25)
    st = mat('8fa39c', '53665f', .85, bump=.55, scale=2, stone=True)
    arch(3.75, 5.6, -.65, 5.2, st, .95); spandrel(4.5, 5.6, -.65, 5.15, 10.25, .42, mat('5f716d', '3f4d49', .88, bump=.5, scale=2, stone=True)); menu_wall([(-5.1, 5.1, -.65, 10.2)])
    wanderer(mat('9c2a4c', '7a1c39', .8, bump=.12, scale=14, sheen=.6))
    light('POINT', (0, -.5, 9.3), 520, (1, .58, .22), .35)
    light('AREA', (-5, -10, 9), 620, (1, .82, .6), 4, (0, 0, 4)); light('AREA', (7, -7, 5), 260, (.45, .8, .95), 3, (0, 0, 4))
    light('POINT', (2.6, 3.4, 1.0), 60, (.3, .7, .75), .5)
    light('POINT', (-20, -4, 11), 900, (1, .58, .25), .8)


def job_menu(): menu_scene(); menu_shot("menu")


def job_menu_depth():
    """How near everything in the menu picture is, white being nearest, so it can shift as you look."""
    menu_scene(); s = C.scene; s.view_settings.view_transform = 'Raw'; s.view_settings.look = 'None'; s.view_settings.exposure = 0; s.cycles.samples = 16
    m = bpy.data.materials.new("depth"); m.use_nodes = True; N, L = m.node_tree.nodes, m.node_tree.links; N.clear()
    cam, near, em, out = (N.new('ShaderNode' + k) for k in ('CameraData', 'MapRange', 'Emission', 'OutputMaterial'))
    for i, v in ((1, 44.0), (2, 34.0)): near.inputs[i].default_value = v
    L.new(cam.outputs['View Z Depth'], near.inputs[0]); L.new(near.outputs[0], em.inputs[0]); L.new(em.outputs[0], out.inputs[0])
    C.view_layer.material_override = m; menu_shot("menu_depth", .25)
    # spread near things outwards, then soften, so a shift stretches wall instead of doubling an edge
    a = pixels("menu_depth"); a[..., 3] = 1
    for f, n in ((np.max, 7), (np.mean, 5)):
        b = np.pad(a, ((n, n), (n, n), (0, 0)), 'edge'); h, w = a.shape[:2]
        b = f([b[i:i + h] for i in range(2 * n + 1)], axis=0); a = f([b[:, i:i + w] for i in range(2 * n + 1)], axis=0)
    store("menu_depth", a)


def job_backdrop():
    reset(60, (.03, .05, .055), exposure=.55); menu_wall()
    light('POINT', (-19, -5, 10.5), 1500, (1, .58, .25), .8); light('POINT', (2, -5, 9.5), 1300, (1, .58, .25), .8); light('AREA', (-8, -16, 1), 500, (.45, .8, .95), 8, (-8, 0, 3)); menu_shot("backdrop")


def job_fighter():
    """Nine frames turning from left to right, seen a little from above like the room.
    The cloak is a separate neutral strip, because each player tints it."""
    TURNS, PITCH, SCALE = 9, math.radians(18), 3; x0, x1, y0, y1 = -34, 34, -54, 30
    reset(); studio(1.1, 9, (0, 0, 1)); before = set(bpy.data.objects)
    f = lambda a, t: 1 + (.3 + .7 * t) * (.22 * abs(math.cos(4.5 * a + .5)) ** .7 - .12)
    cloak = lathe([(.75, 1.75), (1.15, 1.5), (1.25, .8), (1.45, -.4), (1.75, -1.7), (1.8, -2.0)], mat('dedede', 'bdbdbd', .85, bump=.15, scale=9, sheen=.3), n=160, warp=f)
    candle(1.2, 2.8, (0, 0, 1.5), WAX(), [(-2.7, 1.5, .2), (-2.1, .7, .16), (-.9, .6, .15), (-.35, 1.3, .18), (2, 1, .2), (1.2, 1.2, .18)], 5)
    eyes((-.41, 0, 2.95), 1.2, .2, lambda x: -math.sqrt(max(.01, 1.44 - x * x)) + .02)
    lathe([(.9, 1.3), (1.2, 1.35), (1.35, 1.55), (1.2, 1.72), (.9, 1.75)], BRASS(), n=64); ball(.22, (0, -1.32, 1.5), mat('ffd36b', rough=.1, coat=1, glow=.5))
    lea, wood = LEATHER(), WOOD()
    for i in range(6): box((1.9 - .22 * (i % 2), 1.2, .38), (0, 1.75, -.85 + i * .38), lea, .12)
    for z in (-1.2, 1.35): box((2.1, 1.4, .24), (0, 1.75, z), wood, .07)
    lathe([(.42, -1.75), (.3, -1.3)], BRASS(), (0, 1.75, 0))
    parts = set(bpy.data.objects) - before; turn = bpy.data.objects.new("turn", None); C.collection.objects.link(turn)
    for o in parts: o.parent = turn
    cam = bpy.data.objects.new("c", bpy.data.cameras.new("c")); C.collection.objects.link(cam); cam.data.type = 'ORTHO'
    w, h = x1 - x0, y1 - y0; cam.data.ortho_scale = max(w, h) / 10; cam.data.clip_end = 300
    look = Vector((0, math.cos(PITCH), -math.sin(PITCH))); up = Vector((0, math.sin(PITCH), math.cos(PITCH)))
    cam.location = up * (-(y0 + y1) / 20) - look * 60; cam.rotation_euler = look.to_track_quat('-Z', 'Y').to_euler()
    for name in ("cloak", "body"):
        for o in parts:
            if o is cloak: o.is_holdout = name == "body"
            else: o.visible_camera = name == "body"
        strip = []
        for i in range(TURNS):
            turn.rotation_euler.z = math.radians(55) * (i / (TURNS - 1) * 2 - 1)
            snap("turn", cam, w * SCALE, h * SCALE); strip.append(pixels("turn"))
        store("fighter_" + name, np.concatenate(strip, 1))
    reset(); studio(1.1, 6); melt([ball(.5, (.15, 0, .1), LEATHER(), (1.35, 1, .8)), ball(.38, (-.2, 0, .5), LEATHER(), (1, 1, 1.3))], .04, 4); shot("fighter_boot", -8, 10, -10, 5, 6)
    reset(); studio(1.1, 6); w = WAX(); melt([ball(.42, (0, 0, 0), w)] + [ball(.17, (-.24 + i * .16, -.3, .08), w, (1, 1, 1.4)) for i in range(4)], .03, 3); shot("fighter_hand", -7, 7, -7, 7, 6)


def job_guns():
    for k in ('nailer', 'scatter', 'taper', 'bellows', 'urn', 'pot', 'snuffer'):
        reset(); studio(1.25, 8, (2, 0, 0)); gun(k); shot("gun_" + k, -14, 56, -16, 20, 5)


def job_props():
    reset(90, (.09, .11, .12)); studio(.95, 9, (0, 0, 4))
    candle(1, 6, (0, 0, 0), WAX(), [(-2.7, 2.0, .16), (-2.2, .8, .13), (-1.5, .5, .1), (-.75, 1.3, .14), (-.2, .7, .12), (2, 1, .15)], 9); shot("candle", -13.5, 13.5, -65, -5, 8)


def job_ledge():
    # Eight stones repeat every 256 px, so the strip tiles seamlessly.
    reset(80, (.10, .13, .14)); studio(1.3, 14, (0, 0, 0)); rnd = random.Random(11)
    st = mat('9fb3a8', '5f736b', .85, bump=.5, scale=2.0, moss='6f9a4a')
    ws = [3.4, 2.7, 3.9, 2.9, 3.6, 2.6, 3.8, 2.7]; x = -12.8; specs = []
    for w in ws: specs.append((x, w, rnd.uniform(-.12, .1), rnd.uniform(-.15, .15), rnd.uniform(1.5, 1.8))); x += w
    for rep in (-1, 0, 1):
        for x0, w, dz, dy, h in specs:
            o = box((w - .07, 3, h), (0, 0, 0), st, .16); o.location = (x0 + w / 2 + rep * 25.6, dy, -h / 2 + dz)
            s = o.modifiers.new("s", 'SUBSURF'); s.subdivision_type = 'SIMPLE'; s.levels = s.render_levels = 4
            t = bpy.data.textures.new("t", 'CLOUDS'); t.noise_scale = .8; d = o.modifiers.new("d", 'DISPLACE'); d.texture = t; d.strength = .16; d.texture_coords = 'LOCAL'
    cam_rect = (-128, 128, -3, 19); shot("ledge", *cam_rect, 4)


def slab(loops, extrude, bevel, y, m):
    cu = bpy.data.curves.new("s", 'CURVE'); cu.dimensions = '2D'; cu.fill_mode = 'BOTH'; cu.extrude = extrude; cu.bevel_depth = bevel; cu.bevel_resolution = 4
    for pts in loops:
        sp = cu.splines.new('POLY'); sp.points.add(len(pts) - 1); sp.use_cyclic_u = True
        for p, (x, z) in zip(sp.points, pts): p.co = (x, z, 0, 1)
    o = bpy.data.objects.new("s", cu); C.collection.objects.link(o); cu.materials.append(m); o.rotation_euler = (math.pi / 2, 0, 0); o.location = (0, y, 0); return o


def notch(w, r, n=8):
    """Square of half-width w with concave quarter-circle corners of radius r."""
    pts = []
    for cx, cz, a0 in ((w, w, 180), (w, -w, 90), (-w, -w, 0), (-w, w, 270)):
        # sweep each bite so the outline keeps running clockwise
        arc = [math.radians(a0 + 90 * i / n) for i in range(n + 1)]
        if (cx, cz) == (w, -w): arc = [math.radians(90 + 90 * i / n) for i in range(n + 1)]
        pts.append([(cx + r * math.cos(t), cz + r * math.sin(t)) for t in arc])
    return [p for quarter in pts for p in quarter]


def job_plates():
    """96 px plates drawn at double size; the corner 24 px never stretch."""
    slate = lambda a, b: mat(a, b, .8, bump=.12, scale=.5)
    metal = lambda a, b, r=.4: mat(a, b, r, 1, bump=.12, scale=.7)
    kinds = lambda: {
        'panel': (metal('6f7f7c', '3c4745'), slate('1c3036', '152429'), True),
        'stone': (metal('5d6b69', '333d3c'), slate('4c6e6d', '3b5857'), False),
        'stone_hot': (metal('e0a950', '8a5a24', .35), slate('5f8987', '4c706f'), False),
        'stone_down': (metal('8b7040', '4b3a1e'), slate('2b4445', '213637'), False),
        'wax': (metal('d49a45', '83541f', .35), mat('ecd6a4', 'dcc088', .6, sss=.3, bump=.1, scale=.5), False),
        'ember': (metal('c98a3a', '7a4a1a', .35), mat('ee8c22', 'd86e14', .6, bump=.1, scale=.5, glow=.12), False),
        'ember_hot': (metal('f2c468', '9c6a28', .3), mat('ffab3c', 'f08c22', .6, bump=.1, scale=.5, glow=.25), False),
        'off': (metal('3b4543', '252c2b', .6), slate('223438', '1a292c'), False),
        'field': (metal('5d6b69', '333d3c'), slate('0b1519', '081013'), False),
    }
    for name in ('panel', 'stone', 'stone_hot', 'stone_down', 'wax', 'ember', 'ember_hot', 'off', 'field'):
        reset(60, (.16, .19, .20)); rim, face, rivets = kinds()[name]; light('AREA', (0, -9, 13), 1050, (1, .93, .82), 9, (0, 0, 0)); light('AREA', (0, -14, -6), 230, (.7, .88, 1), 8, (0, 0, 0))
        slab([notch(4.5, 1.05), notch(3.98, 1.0)[::-1]], .16, .1, -.1, rim)
        slab([notch(4.2, 1.0)], .05, .05, .55 if name == 'field' else (.12 if not rivets else .35), face)
        if rivets:
            for x in (-3.2, 3.2):
                for z in (-3.2, 3.2): ball(.27, (x, -.05, z), BRASS(), (1, .6, 1))
        shot("plate_" + name, -48, 48, -48, 48, 2)


def job_controls():
    reset(90, (.16, .19, .20)); studio(1.3, 9); ir = IRON(); dk = mat('26373b', '152226', .7, bump=.2, scale=2)
    bpy.ops.mesh.primitive_torus_add(major_radius=4.1, minor_radius=.42, major_segments=96, minor_segments=20, rotation=(math.pi / 2, 0, 0)); C.object.data.materials.append(ir); bpy.ops.object.shade_smooth()
    o = lathe([(.01, .5), (2, .42), (3.4, .1), (4.0, -.1), (4.0, -.3)], dk); o.rotation_euler = (math.pi / 2, 0, 0); o.location = (0, 0, 0)
    for i in range(8): a = math.tau * (i + .5) / 8; ball(.17, (math.cos(a) * 4.1, -.42, math.sin(a) * 4.1), BRASS())
    shot("disc", -48, 48, -48, 48, 2.4)
    reset(90, (.2, .22, .23)); studio(1.2, 8); b = mat('e6e6e6', 'cfcfcf', .45, bump=.06, scale=1.5)
    o = lathe([(.01, .75), (1.2, .85), (2.3, 1.25), (2.9, 1.2), (3.25, .8), (3.35, 0), (3.2, -.3)], b); o.rotation_euler = (math.pi / 2, 0, 0); shot("knob", -36, 36, -36, 36, 2.6)


def job_title():
    reset(110, (.05, .06, .065)); f = bpy.data.fonts.load(FONT)
    def text(m, ex, bev, off, y):
        cu = bpy.data.curves.new("t", 'FONT'); cu.body = "Catacombs"; cu.font = f; cu.size = 14; cu.align_x = 'CENTER'; cu.extrude = ex; cu.bevel_depth = bev; cu.bevel_resolution = 4; cu.offset = off
        o = bpy.data.objects.new("t", cu); C.collection.objects.link(o); cu.materials.append(m); o.rotation_euler = (math.pi / 2, 0, 0); o.location = (0, y, 0); return o
    text(mat('f0d9a2', 'cda05a', .55, sss=.35, bump=.3, scale=.55), .55, .2, -.05, -1)
    text(mat('5b2a14', '2c120a', .55, .7, bump=.3, scale=.8), .5, .3, .34, .5)
    light('AREA', (-14, -22, 24), 9500, (1, .82, .56), 7, (0, 0, 4)); light('AREA', (22, -14, 2), 3000, (.45, .8, .95), 6, (0, 0, 4)); light('AREA', (0, -26, -8), 1900, (1, .55, .25), 8, (0, 0, 4))
    C.view_layer.update(); bb = [Vector(c) for o in bpy.data.objects if o.type == 'FONT' for c in o.bound_box]
    x0, x1 = min(v.x for v in bb) * 10 + 2, max(v.x for v in bb) * 10 + 8; z0, z1 = min(v.y for v in bb) * 10 - 8, max(v.y for v in bb) * 10 + 8
    shot("title", x0, x1, -z1, -z0, 1300 / (x1 - x0))


def job_soft():
    """Flames and smoke are painted with noise, not modelled."""
    F, W, H = 12, 96, 192; body = np.zeros((H, W * F, 4)); core = np.zeros((H, W * F, 4))
    y, x = np.mgrid[0:H, 0:W]; u = (x + .5) / W * 2 - 1; v = 1 - (y + .5) / H  # v: 0 at the wick
    for f in range(F):
        t = math.tau * f / F
        sway = .16 * v ** 1.7 * math.sin(t) + .07 * v * np.sin(v * 7 - 2 * t) + .04 * v * np.sin(v * 13 - 3 * t)
        tall = .90 + .05 * math.sin(2 * t + 1)
        def shape(k, tall):
            q = np.clip(v / tall, 0, 1); wide = k * np.sin(math.pi * q ** .52) ** .9 * (1 - q) ** .32
            return np.clip((wide - np.abs(u - sway)) / (.05 + .20 * q + .05 * k), 0, 1) * (v < tall)
        b = shape(.62, tall); b = b * b * (3 - 2 * b); c = shape(.36, tall * .68); c = c * c * (3 - 2 * c)
        blue = np.exp(-(v / .10) ** 2) * .55
        s = slice(f * W, (f + 1) * W); body[:, s, :3] = (1 - .25 * (1 - b) - .25 * blue)[..., None]; body[:, s, 3] = b * (1 - blue * .7) * .96
        core[:, s, 0] = 1; core[:, s, 1] = .97; core[:, s, 2] = .86; core[:, s, 3] = c * (1 - blue)
    store("flame_body", body); store("flame_core", core)
    N = 128; rng = np.random.default_rng(3); y, x = np.mgrid[0:N, 0:N] / N * 2 - 1; n = np.zeros((N, N))
    for o in range(1, 6):
        for _ in range(5):
            k = rng.normal(size=2) * 1.6 * 1.8 ** o; n += np.sin(k[0] * x + k[1] * y + rng.uniform(0, 7)) / 1.7 ** o / 2.4
    r = np.hypot(x, y); a = np.clip(1 - r - .22 * n * (1 - r * .5), 0, 1) ** 1.2 * np.clip((1 - r) * 5, 0, 1); p = np.ones((N, N, 4)); p[..., :3] = (.82 + .18 * np.clip(n - y * .6, -1, 1))[..., None]; p[..., 3] = np.clip(a * 1.15, 0, 1); store("smoke", p)


WALL, LIP = 16.0, 1.4  # how far the back wall stands behind the play plane, and floors in front of it
FINE = 1.5  # picture pixels per game unit
DIM = .85  # keeps the back wall quieter than the floors


class SetMesh:
    """The low-detail set the game draws, in game units, wearing the pictures rendered here."""

    def __init__(self): self.v, self.t, self.f = [], [], {}

    def face(self, skin, pts, uvs, shade=(1, 1, 1, 1)):
        """pts are (x, y into the wall, z up), clockwise as the player sees them."""
        n = len(self.v)
        for (x, y, z), (u, v), k in zip(pts, uvs, shade): self.v.append((x * 10, z * 10, -y * 10, k)); self.t.append((u, 1 - v))
        self.f.setdefault(skin, []).append([n + i for i in range(len(pts))])

    def front(self, pts, look=None, shade=(1, 1, 1, 1)):
        """Wears the straight-on picture, which is split down the middle. look: where to read it, if not at pts."""
        look = look or [(x, z) for x, y, z in pts]; half = 0 if sum(p[0] for p in look) / len(look) < 180 else 1
        self.face("room_%d" % half, pts, [((x - 180 * half) / 180, -z / 200) for x, z in look], shade)

    def panel(self, x0, x1, z0, z1, y, k=1):
        for a, b in ((x0, min(x1, 180)), (max(x0, 180), x1)):
            if b > a: self.front([(a, y, z1), (b, y, z1), (b, y, z0), (a, y, z0)], [(max(.2, a), min(-.2, z1)), (min(359.8, b), min(-.2, z1)), (min(359.8, b), max(-199.8, z0)), (max(.2, a), max(-199.8, z0))], (k,) * 4)

    def save(self, path):
        with open(path, "w") as f:
            f.write("# Written by art/build_art.py\n")
            f.writelines("v %.2f %.2f %.2f %.3f %.3f %.3f\n" % (x, y, z, k, k, k) for x, y, z, k in self.v)
            f.writelines("vt %.6f %.6f\n" % t for t in self.t)
            for skin in ("room_0", "room_1", "faces", "props"):
                f.write("usemtl %s\n" % skin)
                f.writelines("f " + " ".join("%d/%d" % (i + 1, i + 1) for i in q) + "\n" for q in self.f[skin])


def job_props3d():
    """Cut-outs that stand inside the set: alcove contents, the wall candle and a length of chain."""
    rects = {'urn': (-30, 30, -70, 4), 'skulls': (-40, 40, -44, 4), 'bones': (-42, 42, -46, 4), 'sconce': (-20, 20, -30, 24), 'chain': (-10, 10, -50, 0)}
    tiles = {}
    for name, r in rects.items():
        reset(64, (.05, .07, .075), exposure=.55 if name in ('urn', 'skulls', 'bones') else .8)
        if name == 'chain':
            iron = DARKIRON()
            for i in range(-1, 6):
                bpy.ops.mesh.primitive_torus_add(major_radius=.78, minor_radius=.2, major_segments=32, minor_segments=12, location=(0, 0, .6 + i * 1.25), rotation=(math.pi / 2, 0, 0 if i % 2 else math.pi / 2 - .35)); C.object.data.materials.append(iron); bpy.ops.object.shade_smooth()
            light('AREA', (-14, -16, 14), 2600, (.74, .9, 1), 8, (0, 0, 2.5))
        elif name == 'sconce':
            candle(.6, 2.2, (0, 0, 0), WAX(), [(-2.4, .9, .1), (-.8, .6, .09)], 4); m = Masonry(2); m.block(-1.7, 1.7, -.8, 0, -1.1, .3, 3, 1.1); m.block(-1.0, 1.0, -2.0, -.7, -.3, .3, 2, .95); m.done(rock('cfcfbe', .3))
            light('POINT', (0, -3, 4.5), 700, (1, .6, .28), .6); light('AREA', (-6, -12, 10), 500, (.74, .9, 1), 6)
        else:
            relic(name); light('AREA', (-9, -14, 12), 900, (1, .72, .42), 6, (0, 0, 3)); light('AREA', (9, -12, 6), 420, (.6, .85, 1), 6, (0, 0, 3))
        shot(name, *r, 2); tiles[name] = pixels(name)
    sheet = np.zeros((round(148 * DRAFT), round(608 * DRAFT), 4), np.float32); x = 0; where = {}
    for name, a in tiles.items():
        h, w = a.shape[:2]; sheet[:h, x:x + w] = a; where[name] = (rects[name], (x / sheet.shape[1], 0, (x + w) / sheet.shape[1], h / sheet.shape[0])); x += w + round(8 * DRAFT)
    store("props", sheet); return where


def job_room():
    """The whole crypt as one lit scene, read from the game's own map so walls match play.
    Writes the set's mesh, room.obj, and the pictures it wears: straight on, and one per floor and side."""
    import re
    where = job_props3d()
    src = open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "../scripts/game/crypt_map.gd")).read()
    part = lambda name: src[src.index("const " + name):].split("]\n")[0]
    solids = [tuple(float(n) / 10 for n in m) for m in re.findall(r"Rect2\((\d+), (\d+), (\d+), (\d+)\)", part("SOLIDS"))]
    lamps = [(float(x) / 10, float(y) / 10) for x, y in re.findall(r"Vector2\((\d+), (\d+)\)", part("LAMPS"))]
    clear = lambda x0, y0, x1, y1: not any(x0 < x + w and x1 > x and y0 < y + h and y1 > y for x, y, w, h in solids)
    reset(48, (.030, .048, .052), exposure=1.0); C.scene.render.use_persistent_data = True
    wall_m, solid_m, floor_m, grout = rock('6f7f7a'), rock('cfcfbe', .75), rock('d8d4c2', .2), mat('5b625c', '3f4642', .95, bump=.5, scale=2)
    out = SetMesh()
    # alcoves in pairs either side of a candle, sitting on whole courses
    holes, kinds, relics = [], ('urn', 'skulls', '', 'bones'), []
    place = stamp(lambda: niche(mat('6c7a74', '45524d', .88, bump=.5, scale=2, stone=True)))
    for t in (36, 78, 127, 155):
        for bay in (31.7, 79, 126.3, 233.7, 281, 328.3):
            for x in (bay - 11, bay + 11):
                top = 8 + round((t - 8) / 7) * 7
                if clear(x - 7, top - 1, x + 7, top + 15): place(x, WALL - .1, -(top + 14)); relics.append((x, -(top + 14), kinds[len(holes) % 4])); holes.append((x - 5.6, x + 5.6, -(top + 14), -top))
    back = Masonry(5); rows = lambda y: -(8 + 7 * y)
    for x0, x1 in ((6, 150), (210, 354)):
        back.courses(x0, x1, rows(27), rows(0), 7, 14.4, WALL, .42, 1, .12, 1, holes); mortar(x0, x1, rows(27), rows(0), WALL + .22, grout, holes)
        xs, zs = sorted({x0, x1, *[c for h in holes for c in h[:2] if x0 < c < x1]}), sorted({rows(27), rows(0), *[c for h in holes for c in h[2:]]})
        for a, b in zip(xs, xs[1:]):
            for c, d in zip(zs, zs[1:]):
                if not any(p <= a and b <= q and e <= c and d <= f for p, q, e, f in holes): out.panel(a, b, c, d, WALL, DIM)
    # the well is a round shaft, so it falls into shade at its sides by itself
    curve = lambda x: 15 * math.sqrt(max(0, 1 - ((x - 180) / 30.5) ** 2))
    back.courses(150, 210, rows(27), rows(0), 7, 10, WALL, .42, 1, .12, .85, (), curve); mortar(150, 210, rows(27), rows(0), WALL + .22, grout, (), curve)
    for j in range(27):
        w = 6.4 if j % 2 else 4.2
        for a, b in ((150 - w, 150.4), (209.6, 210 + w)): back.block(a, b, rows(j + 1) + .16, rows(j) - .16, WALL - .7, .7, 6, 1.12)
    back.done(wall_m)
    line = [(150, WALL)] + [(180 - 30 * math.cos(math.pi * i / 24), WALL + curve(180 - 30 * math.cos(math.pi * i / 24))) for i in range(25)] + [(210, WALL)]
    for (a, ya), (b, yb) in zip(line, line[1:]): out.front([(a, ya, rows(0)), (b, yb, rows(0)), (b, yb, rows(27)), (a, ya, rows(27))], None, (DIM,) * 4)
    # alcoves: the flat around the arch, its lining, and a back wall you only see part of
    for x, z, kind in relics:
        rim = [(-4.5, 0)] + [(-4.5 * math.cos(math.pi * i / 14), 7.7 + 4.5 * math.sin(math.pi * i / 14)) for i in range(15)] + [(4.5, 0)]
        away = [(-1, 0)] + [(-math.cos(math.pi * i / 14), math.sin(math.pi * i / 14)) for i in range(15)] + [(1, 0)]; deep = WALL + 5
        edge = [(-5.6, 0)] + [(-5.6 if i < 4 else 5.6 if i > 10 else -5.6 + 11.2 * (i - 4) / 6, 7.7 + 6.3 * min(1, i / 4, (14 - i) / 4)) for i in range(15)] + [(5.6, 0)]
        P = lambda p, y: (x + p[0], y, z + p[1])
        for i in range(len(rim) - 1):
            out.front([P(edge[i], WALL), P(edge[i + 1], WALL), P(rim[i + 1], WALL), P(rim[i], WALL)], None, (DIM,) * 4)
            near, far = ([(x + rim[j][0] + away[j][0] * k, z + rim[j][1] + away[j][1] * k) for j in (i, i + 1)] for k in (.12, .8))
            out.front([P(rim[i], WALL), P(rim[i + 1], WALL), P(rim[i + 1], deep), P(rim[i], deep)], [near[0], near[1], far[1], far[0]], (.8, .8, .3, .3))
            out.front([P((0, 0), deep), P(rim[i], deep), P(rim[i + 1], deep)], None, (.95,) * 3)
        out.front([P((-4.5, 0), WALL), P((-4.5, 0), deep), P((4.5, 0), deep), P((4.5, 0), WALL)], [(x - 4.5, z - .3), (x - 4.5, z - 2.2), (x + 4.5, z - 2.2), (x + 4.5, z - .3)], (1, .5, .5, 1))
    # floors, ceilings and pillars
    front, hung, cuts = Masonry(9), Masonry(10), []  # hung: platforms with open air behind, so they stay out of the wall's picture
    ghosts = []
    from mathutils import Matrix
    open_ = lambda x0, y0, x1, y1, n=12: any(clear(x0 + (x1 - x0) * (i + .5) / n, y0 + (y1 - y0) * (i + .5) / n, x0 + (x1 - x0) * (i + .5) / n + .01, y0 + (y1 - y0) * (i + .5) / n + .01) for i in range(n))
    for x, y, w, h in solids:
        z1, z0 = -y, -(y + h); capped = y > 0 and open_(x, y - .5, x + w, y - .5); cap = 1.9 if capped else 0
        core = box((w - .7, WALL + LIP, h - .7), (x + w / 2, .32 + (WALL - LIP) / 2, -(y + h / 2)), grout, .2)
        floats = 150 < x and x + w < 210; face = hung if floats else front
        face.courses(x, x + w, z0, z1 - cap, 6.6, 12.5, -LIP, .65, .8, .14, .92)
        if cap: face.courses(x, x + w, z1 - cap, z1, 5, 9.5, -LIP - .1, .6, .8, .12, 1.2)
        # the front runs past the map's edge, so a leaning view never sees round it
        if floats: ghosts.append(core); cuts.append((w, h, (x + w / 2, -LIP, (z0 + z1) / 2), (0, -1, 0), [(x, -LIP, z1), (x + w, -LIP, z1), (x + w, -LIP, z0), (x, -LIP, z0)]))
        else: out.panel(x - 2 * (x == 0), x + w + 2 * (x + w == 360), z0 - 2 * (y + h == 200), z1 + 2 * (y == 0), -LIP)
        if capped:
            m = Masonry(len(cuts)); m.courses(0, w, 0, WALL + LIP, 5.8, 9.5, 0, .5, .8, .12, 1.12)
            o = m.done(floor_m); ghosts += [o] * floats; o.matrix_world = Matrix(((1, 0, 0, x), (0, 0, 1, -LIP), (0, -1, 0, z1), (0, 0, 0, 1)))
            cuts.append((w, WALL + LIP, (x + w / 2, (WALL - LIP) / 2, z1), (0, 0, 1), [(x, WALL, z1), (x + w, WALL, z1), (x + w, -LIP, z1), (x, -LIP, z1)]))
        for right in (0, 1):
            at = x + w * right; side = 1 if right else -1
            if 0 < at < 360 and open_(at + .5 * side, y, at + .5 * side, y + h, max(4, round(h / 3))):
                m = Masonry(50 + len(cuts)); m.courses(0, WALL + LIP, z0, z1 - cap, 6.6, 9, 0, .6, .8, .14, .95)
                if cap: m.courses(0, WALL + LIP, z1 - cap, z1, 5, 9, 0, .5, .8, .12, 1.15)
                o = m.done(solid_m); ghosts += [o] * floats; o.matrix_world = Matrix(((0, -side, 0, at), (side, 0, 0, -LIP if right else WALL), (0, 0, 1, 0), (0, 0, 0, 1)))
                y0, y1 = (-LIP, WALL) if right else (WALL, -LIP)
                # stored lying down: its top edge runs along the strip's near end
                cuts.append((h, WALL + LIP, (at, (WALL - LIP) / 2, (z0 + z1) / 2), (side, 0, 0), [(at, y0, z1), (at, y1, z1), (at, y1, z0), (at, y0, z0)]))
    front.done(solid_m); ghosts.append(hung.done(solid_m))
    for x, y in lamps: light('POINT', (x, WALL - 5, -(y - 3)), 3600, (1, .55, .22), .6)
    d = bpy.data.lights.new("moon", 'SUN'); d.energy = 1.35; d.color = (.74, .9, 1); d.angle = math.radians(38); o = bpy.data.objects.new("moon", d); C.collection.objects.link(o)
    o.rotation_euler = Vector((.35, 1, -1.05)).to_track_quat('-Z', 'Y').to_euler()
    light('AREA', (180, WALL, -9), 6500, (.5, .85, .95), 24, (180, WALL + 3, -190))
    for o in ghosts: o.visible_camera = False
    for i in (0, 1): shot("room_%d" % i, i * 1800, (i + 1) * 1800, 0, 2000, FINE)
    for o in ghosts: o.visible_camera = True
    # one picture per floor and side, packed as rows of strips
    PX, ROW, WIDE = FINE * 10, round(FINE * 10 * (WALL + LIP)), 3072; at = [0, 0]; spots = []
    for long, *_ in cuts:
        if at[0] + round(long * PX) > WIDE: at = [0, at[1] + ROW + 4]
        spots.append(tuple(at)); at[0] += round(long * PX) + 4
    high = -(-(at[1] + ROW) // 4) * 4; sheet = np.zeros((round(high * DRAFT), round(WIDE * DRAFT), 4), np.float32); sheet[..., 3] = 1
    cam = bpy.data.objects.new("c", bpy.data.cameras.new("c")); C.collection.objects.link(cam); cam.data.type = 'ORTHO'; cam.data.clip_end = 40
    for (long, deep, mid, out_, pts), (sx, sy) in zip(cuts, spots):
        n = Vector(out_); level = out_[0] == 0; w, h = (long, deep) if level else (deep, long)
        cam.location = Vector(mid) + n * 3; cam.rotation_euler = (0, 0, 0) if out_[2] else (math.pi / 2, 0, math.pi / 2 * out_[0]); cam.data.ortho_scale = max(w, h)
        snap("cut", cam, round(w * PX), round(h * PX)); a = pixels("cut")
        if not level: a = a.transpose(1, 0, 2)  # rows now run from the face's left edge to its right
        X, Y = round(sx * DRAFT), round(sy * DRAFT); a = a[:sheet.shape[0] - Y, :sheet.shape[1] - X]; sheet[Y:Y + a.shape[0], X:X + a.shape[1], :3] = a[..., :3]
        e = 2.0; l, r, t, b = (sx + e) / WIDE, (sx + long * PX - e) / WIDE, (sy + e) / high, (sy + deep * PX - e) / high
        out.face("faces", pts, [(l, t), (r, t), (r, b), (l, b)] if level else [(l, t), (l, b), (r, b), (r, t)])
    store("faces", sheet)
    def cutout(name, x, y, z):
        (x0, x1, y0, y1), (u0, v0, u1, v1) = where[name]
        out.face("props", [(x + x0 / 10, y, z - y0 / 10), (x + x1 / 10, y, z - y0 / 10), (x + x1 / 10, y, z - y1 / 10), (x + x0 / 10, y, z - y1 / 10)], [(u0, v0), (u1, v0), (u1, v1), (u0, v1)])
    # furthest first, because they are blended
    for x, z, kind in relics:
        if kind: cutout(kind, x, WALL + 2.2, z)
    for x, y in lamps: cutout('sconce', x, WALL - 1.1, -(y + 1.3))
    for y in (12, 2):
        for x, a, b in ((170, 8, 90), (190, 8, 90), (175, 94, 142), (185, 94, 142)):
            for i in range(int((b - a) / 5) + 1): cutout('chain', x, y, -(b - 5 * i))
    out.save(os.path.join(OUT, "room.obj"))


for j in JOBS: globals()["job_" + j]()
