"""Thrilltopia Zoo animal kit (Blender 4/5). Shared modelling + texture + rig + export helpers.
Conventions: metres, Z up, animal faces -Y, animal's left side = +X, feet on z=0.
"""
import bpy, bmesh, math, os
import numpy as np
from mathutils import Vector, Euler

ROOT = r"G:\roblox games\amusement park\zoo_animals"

# ------------------------------------------------------------------ colours / noise
def hexc(h):
    h = h.lstrip('#')
    return np.array([int(h[i:i+2], 16) / 255.0 for i in (0, 2, 4)])

def smooth(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)

def _h(ix, iy, iz):
    v = np.sin(ix * 127.1 + iy * 311.7 + iz * 74.7) * 43758.5453
    return v - np.floor(v)

def vnoise(P):
    x, y, z = P[:, 0], P[:, 1], P[:, 2]
    ix, iy, iz = np.floor(x), np.floor(y), np.floor(z)
    fx, fy, fz = x - ix, y - iy, z - iz
    fx, fy, fz = [t * t * (3 - 2 * t) for t in (fx, fy, fz)]
    def l(a, b, t): return a + (b - a) * t
    c = lambda dx, dy, dz: _h(ix + dx, iy + dy, iz + dz)
    return l(l(l(c(0,0,0), c(1,0,0), fx), l(c(0,1,0), c(1,1,0), fx), fy),
             l(l(c(0,0,1), c(1,0,1), fx), l(c(0,1,1), c(1,1,1), fx), fy), fz)

def lerp(a, b, t):
    t = np.asarray(t)
    if t.ndim == 1: t = t[:, None]
    return a + (b - a) * t

# ------------------------------------------------------------------ scene
def reset():
    if bpy.context.object and bpy.context.object.mode != 'OBJECT':
        bpy.ops.object.mode_set(mode='OBJECT')
    for o in list(bpy.data.objects): bpy.data.objects.remove(o, do_unlink=True)
    for coll in (bpy.data.meshes, bpy.data.armatures, bpy.data.materials, bpy.data.images):
        for d in list(coll): coll.remove(d)

def _link(name, bm):
    me = bpy.data.meshes.new(name); bm.to_mesh(me); bm.free()
    o = bpy.data.objects.new(name, me); bpy.context.collection.objects.link(o)
    return o

def blob(name, c, r, rot=(0, 0, 0), seg=14, rings=9):
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=seg, v_segments=rings, radius=1.0)
    bmesh.ops.scale(bm, vec=Vector(r), verts=bm.verts)
    bmesh.ops.rotate(bm, cent=(0, 0, 0), matrix=Euler([math.radians(a) for a in rot]).to_matrix(), verts=bm.verts)
    bmesh.ops.translate(bm, vec=Vector(c), verts=bm.verts)
    return _link(name, bm)

def tube(name, pts, radii, sides=14, cap=True):
    pts = [Vector(p) for p in pts]; n = len(pts)
    bm = bmesh.new(); rings = []
    for i, p in enumerate(pts):
        t = (pts[min(i + 1, n - 1)] - pts[max(i - 1, 0)]).normalized()
        ref = Vector((0, 0, 1)) if abs(t.z) < 0.9 else Vector((1, 0, 0))
        u = t.cross(ref).normalized(); v = t.cross(u).normalized()
        r = radii[i]; a, b = (r, r) if not isinstance(r, (tuple, list)) else r
        rings.append([bm.verts.new(p + u * (math.cos(2 * math.pi * k / sides) * a) + v * (math.sin(2 * math.pi * k / sides) * b)) for k in range(sides)])
    for i in range(n - 1):
        for k in range(sides):
            bm.faces.new((rings[i][k], rings[i][(k + 1) % sides], rings[i + 1][(k + 1) % sides], rings[i + 1][k]))
    if cap:
        for idx, rev in ((0, True), (n - 1, False)):
            c = bm.verts.new(pts[idx] + (pts[idx] - pts[1 if idx == 0 else n - 2]).normalized() * 0.0)
            for k in range(sides):
                a_, b_ = rings[idx][k], rings[idx][(k + 1) % sides]
                bm.faces.new((c, b_, a_) if rev else (c, a_, b_))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return _link(name, bm)

def mirror_pts(pts):  # mirror X
    return [(-x, y, z) for x, y, z in pts]

def _select(objs):
    bpy.ops.object.select_all(action='DESELECT')
    for o in objs: o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]

def join(objs, name):
    _select(objs)
    bpy.ops.object.join()
    o = bpy.context.view_layer.objects.active; o.name = name; o.data.name = name
    return o

def fuse(objs, name, voxel=0.04, smooth_iter=12, target_tris=6000):
    o = join(objs, name)
    o.data.remesh_voxel_size = voxel
    bpy.ops.object.voxel_remesh()
    m = o.modifiers.new('s', 'SMOOTH'); m.factor = 0.6; m.iterations = smooth_iter
    bpy.ops.object.modifier_apply(modifier=m.name)
    bm = bmesh.new(); bm.from_mesh(o.data)
    bmesh.ops.triangulate(bm, faces=bm.faces); bm.to_mesh(o.data); bm.free()
    cur = len(o.data.polygons)
    if cur > target_tris:
        d = o.modifiers.new('d', 'DECIMATE'); d.ratio = target_tris / cur
        bpy.ops.object.modifier_apply(modifier=d.name)
    return o

def set_region(o, rid):
    me = o.data
    a = me.attributes.get('region') or me.attributes.new('region', 'INT', 'FACE')
    a.data.foreach_set('value', [rid] * len(me.polygons))

def shade_smooth(o):
    o.data.polygons.foreach_set('use_smooth', [True] * len(o.data.polygons)); o.data.update()

# ------------------------------------------------------------------ UV + texture
def unwrap(o, margin=0.004):
    _select([o]); bpy.ops.object.mode_set(mode='EDIT')
    bpy.ops.mesh.select_all(action='SELECT')
    bpy.ops.uv.smart_project(angle_limit=math.radians(66), island_margin=margin)
    bpy.ops.object.mode_set(mode='OBJECT')

def bake_texture(o, colorfn, region_colors, size=1024, name='tex'):
    me = o.data; me.calc_loop_triangles()
    nv = len(me.vertices)
    V = np.empty(nv * 3); me.vertices.foreach_get('co', V); V = V.reshape(-1, 3)
    N = np.empty(nv * 3); me.vertex_normals.foreach_get('vector', N); N = N.reshape(-1, 3)
    nl = len(me.loops); UV = np.empty(nl * 2); me.uv_layers.active.data.foreach_get('uv', UV); UV = UV.reshape(-1, 2)
    reg = np.zeros(len(me.polygons), dtype=np.int32)
    if 'region' in me.attributes: me.attributes['region'].data.foreach_get('value', reg)
    tris = me.loop_triangles
    nt = len(tris)
    tv = np.empty(nt * 3, dtype=np.int32); tris.foreach_get('vertices', tv); tv = tv.reshape(-1, 3)
    tl = np.empty(nt * 3, dtype=np.int32); tris.foreach_get('loops', tl); tl = tl.reshape(-1, 3)
    tp = np.empty(nt, dtype=np.int32); tris.foreach_get('polygon_index', tp)
    PX, PY, PP, PN, PR = [], [], [], [], []
    for i in range(nt):
        uv = UV[tl[i]] * size
        mn = np.floor(uv.min(0)).astype(int) - 1; mx = np.ceil(uv.max(0)).astype(int) + 1
        mn = np.clip(mn, 0, size - 1); mx = np.clip(mx, 0, size - 1)
        xs, ys = np.meshgrid(np.arange(mn[0], mx[0] + 1), np.arange(mn[1], mx[1] + 1))
        xs = xs.ravel(); ys = ys.ravel(); px = np.stack([xs + .5, ys + .5], 1)
        a, b, c = uv
        d = (b[1] - c[1]) * (a[0] - c[0]) + (c[0] - b[0]) * (a[1] - c[1])
        if abs(d) < 1e-9: continue
        w0 = ((b[1] - c[1]) * (px[:, 0] - c[0]) + (c[0] - b[0]) * (px[:, 1] - c[1])) / d
        w1 = ((c[1] - a[1]) * (px[:, 0] - c[0]) + (a[0] - c[0]) * (px[:, 1] - c[1])) / d
        w2 = 1 - w0 - w1
        m = (w0 >= -0.02) & (w1 >= -0.02) & (w2 >= -0.02)
        if not m.any(): continue
        W = np.stack([w0[m], w1[m], w2[m]], 1)
        PX.append(xs[m]); PY.append(ys[m])
        PP.append(W @ V[tv[i]]); PN.append(W @ N[tv[i]]); PR.append(np.full(m.sum(), reg[tp[i]]))
    PX = np.concatenate(PX); PY = np.concatenate(PY); PP = np.concatenate(PP)
    PN = np.concatenate(PN); PN /= (np.linalg.norm(PN, axis=1, keepdims=True) + 1e-9); PR = np.concatenate(PR)
    col = colorfn(PP, PN)
    for rid, h in region_colors.items():
        mk = PR == rid
        if mk.any(): col[mk] = hexc(h)
    col = np.clip(col, 0, 1)
    img = np.zeros((size, size, 4)); img[..., 3] = 1; filled = np.zeros((size, size), bool)
    img[PY, PX, :3] = col; filled[PY, PX] = True
    for _ in range(6):  # dilate for seam padding
        for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            sh = np.roll(filled, (dy, dx), (0, 1)); si = np.roll(img, (dy, dx), (0, 1))
            add = sh & ~filled; img[add] = si[add]; filled |= add
    im = bpy.data.images.new(name, size, size, alpha=False)
    im.pixels.foreach_set(img.astype(np.float32).ravel()); im.update()
    path = os.path.join(ROOT, 'tex', name + '.png')
    im.filepath_raw = path; im.file_format = 'PNG'; im.save()
    mat = bpy.data.materials.new(name + '_mat'); mat.use_nodes = True
    nt_ = mat.node_tree; bsdf = next(n for n in nt_.nodes if n.type == 'BSDF_PRINCIPLED')
    tex = nt_.nodes.new('ShaderNodeTexImage'); tex.image = im
    nt_.links.new(tex.outputs['Color'], bsdf.inputs['Base Color'])
    bsdf.inputs['Roughness'].default_value = 0.85
    o.data.materials.clear(); o.data.materials.append(mat)
    return path

# ------------------------------------------------------------------ rig
def seg_dist(P, a, b):
    a = np.array(a); b = np.array(b); ab = b - a
    t = np.clip(((P - a) @ ab) / (ab @ ab + 1e-12), 0, 1)
    return np.linalg.norm(P - (a + t[:, None] * ab), axis=1)

def rig(o, bones, name, overrides=None, power=4.0, topn=3, mult=None):
    """bones: list of (name, head, tail, parent). overrides: {region_id: bone}. mult: {bone: weight mult}."""
    overrides = overrides or {}; mult = mult or {}
    bpy.ops.object.armature_add(enter_editmode=True)
    arm = bpy.context.object; arm.name = name + '_Armature'; arm.data.name = name + '_Armature'
    eb = arm.data.edit_bones
    for b in list(eb): eb.remove(b)
    for n, h, t, p in bones:
        e = eb.new(n); e.head = Vector(h); e.tail = Vector(t)
    for n, h, t, p in bones:
        if p: eb[n].parent = eb[p]
    bpy.ops.object.mode_set(mode='OBJECT')
    me = o.data; nv = len(me.vertices)
    V = np.empty(nv * 3); me.vertices.foreach_get('co', V); V = V.reshape(-1, 3)
    D = np.stack([seg_dist(V, h, t) for n, h, t, p in bones], 1)
    Wt = 1.0 / (D ** power + 1e-6)
    for i, (n, *_) in enumerate(bones): Wt[:, i] *= mult.get(n, 1.0)
    # region overrides (per vertex via faces)
    reg = np.zeros(len(me.polygons), dtype=np.int32)
    if 'region' in me.attributes: me.attributes['region'].data.foreach_get('value', reg)
    names = [b[0] for b in bones]
    forced = {}
    for pi, poly in enumerate(me.polygons):
        if reg[pi] in overrides:
            for v in poly.vertices: forced[v] = overrides[reg[pi]]
    for n in names:
        if n not in o.vertex_groups: o.vertex_groups.new(name=n)
    for v in range(nv):
        if v in forced:
            o.vertex_groups[forced[v]].add([v], 1.0, 'REPLACE'); continue
        w = Wt[v]; idx = np.argsort(-w)[:topn]; s = w[idx].sum()
        for i in idx:
            if w[i] / s > 0.02: o.vertex_groups[names[i]].add([v], float(w[i] / s), 'REPLACE')
    o.parent = arm
    m = o.modifiers.new('Armature', 'ARMATURE'); m.object = arm
    return arm

def export_fbx(o, arm, name, scale=0.028):
    _select([o, arm]); o.select_set(True); arm.select_set(True)
    path = os.path.join(ROOT, 'export', name + '.fbx')
    bpy.ops.export_scene.fbx(filepath=path, use_selection=True, object_types={'ARMATURE', 'MESH'},
                             add_leaf_bones=False, use_armature_deform_only=True, bake_anim=False,
                             path_mode='STRIP', mesh_smooth_type='FACE', global_scale=scale)
    return path

def save_blend(name):
    bpy.context.preferences.filepaths.save_version = 0
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(ROOT, 'blend', name + '.blend'))

def mirror_parts(bones):
    out = []
    for n, h, t, p in bones:
        out.append((n, h, t, p))
    return out


# ------------------------------------------------------------------ extra noise / patterns
def cellular(P, scale=1.0):
    """returns (F1, F2) distances of jittered-grid worley noise (vectorised)."""
    Q = P * scale; base = np.floor(Q)
    f1 = np.full(len(P), 9.0); f2 = np.full(len(P), 9.0)
    for dx in (-1, 0, 1):
        for dy in (-1, 0, 1):
            for dz in (-1, 0, 1):
                c = base + np.array([dx, dy, dz])
                j = np.stack([_h(c[:,0]+1.3, c[:,1], c[:,2]), _h(c[:,0], c[:,1]+2.1, c[:,2]), _h(c[:,0], c[:,1], c[:,2]+3.7)], 1)
                d = np.linalg.norm(Q - (c + j), axis=1)
                m = d < f1; f2 = np.where(m, f1, np.minimum(f2, d)); f1 = np.where(m, d, f1)
    return f1 / scale, f2 / scale

def cell_id(P, scale=1.0):
    Q = P * scale; base = np.floor(Q); best = np.full(len(P), 9.0); idv = np.zeros(len(P))
    for dx in (-1, 0, 1):
        for dy in (-1, 0, 1):
            for dz in (-1, 0, 1):
                c = base + np.array([dx, dy, dz])
                j = np.stack([_h(c[:,0]+1.3, c[:,1], c[:,2]), _h(c[:,0], c[:,1]+2.1, c[:,2]), _h(c[:,0], c[:,1], c[:,2]+3.7)], 1)
                d = np.linalg.norm(Q - (c + j), axis=1)
                m = d < best; best = np.where(m, d, best); idv = np.where(m, _h(c[:,0]*3.1, c[:,1]*1.7, c[:,2]*2.3), idv)
    return idv

# ------------------------------------------------------------------ high level
def build(name, body_parts, details, colorfn, region_colors, bones, overrides=None, voxel=0.035,
          smooth_iter=14, target_tris=7000, tex=1024, scale=0.023, power=4.0, mult=None, topn=3):
    """body_parts: list of objects to fuse. details: list of (obj, region_id). Produces blend + fbx + tex."""
    body = fuse(body_parts, name, voxel=voxel, smooth_iter=smooth_iter, target_tris=target_tris)
    set_region(body, 0)
    for o, r in details: set_region(o, r)
    m = join([body] + [o for o, r in details], name)
    shade_smooth(m); unwrap(m)
    bake_texture(m, colorfn, region_colors, size=tex, name=name + '_tex')
    arm = rig(m, bones, name, overrides=overrides or {}, power=power, mult=mult, topn=topn)
    save_blend(name.lower())
    path = export_fbx(m, arm, name.lower(), scale=scale)
    tris = sum(len(p.vertices) - 2 for p in m.data.polygons)
    print('BUILT', name, 'tris', tris, 'bones', len(bones), 'fbx', path)
    return m, arm

def eyes(s_list, c, r, pupil=True, sclera_r=1.0):
    """returns detail list of eye + pupil pairs. c=(x,y,z) for the +x side eye."""
    out = []
    for s in s_list:
        out.append((blob('eye', (c[0]*s, c[1], c[2]), r, seg=14, rings=10), 1))
        if pupil:
            out.append((blob('pupil', (c[0]*s, c[1]-r[1]*0.6, c[2]), (r[0]*0.5, r[1]*0.5, r[2]*0.7), seg=10, rings=8), 2))
    return out

def quad(p):
    """Generic four-legged body. Returns (parts, bones). All lengths in metres, facing -Y."""
    parts = []; bones = []
    cy, hy, bz = p['chest_y'], p['hip_y'], p['back_z']
    tw, th = p['tw'], p['th']
    mid = (cy + hy) / 2
    parts.append(tube('torso', [(0, cy, bz - 0.04), (0, cy + (hy - cy) * 0.25, bz + 0.03), (0, mid + (hy - cy) * 0.1, bz), (0, hy - (hy - cy) * 0.2, bz - 0.04), (0, hy + p.get('rump', 0.25), bz - 0.1)],
                     [(tw * 0.9, th * 0.92), (tw, th), (tw * 0.98, th * 0.96), (tw * 0.95, th * 0.95), (tw * 0.8, th * 0.78)]))
    fx, bx = p['fx'], p['bx']; fz = p['f_z']; bzs = p['b_z']  # joint heights lists
    fr, br = p['f_r'], p['b_r']; paw = p['paw']
    fy, by = p['fl_y'], p['bl_y']
    straight = p.get('straight', False)
    for s, S in ((1, 'L'), (-1, 'R')):
        fpts = [(fx * s, fy, fz[0]), (fx * s * 1.02, fy - 0.03, fz[1]), (fx * s, fy - 0.06, fz[2])]
        parts.append(tube('fl', fpts, fr))
        parts.append(blob('fpaw', (fx * s, fy - 0.06 - paw[3], paw[2]), (paw[0], paw[1], paw[2])))
        parts.append(blob('shoulder', (fx * s * 0.97, fy, fz[0] + 0.03), (fr[0] * 0.95, fr[0] * 1.35, fr[0] * 1.4)))
        if straight:
            bpts = [(bx * s, by, bzs[0]), (bx * s * 1.01, by + 0.02, bzs[1]), (bx * s, by + 0.04, bzs[3] if len(bzs) > 3 else bzs[2])]
            parts.append(tube('bl', bpts, br[:3] if len(br) > 3 else br))
        else:
            bpts = [(bx * s, by, bzs[0]), (bx * s * 1.05, by - 0.15, bzs[1]), (bx * s * 0.95, by + 0.13, bzs[2]), (bx * s * 0.92, by + 0.09, bzs[3])]
            parts.append(tube('bl', bpts, br))
        parts.append(blob('thigh', (bx * s * 1.05, by, bzs[0] - 0.06), (br[0] * 0.95, br[0] * 1.35, br[0] * 1.4)))
        parts.append(blob('bpaw', (bx * s * 0.92, by + 0.09 - paw[3] * 0.3, paw[2]), (paw[0], paw[1] * 1.05, paw[2])))
        bones += [
            ('F' + S + '_Upper', (fx * s, fy, fz[0]), (fx * s * 1.02, fy - 0.03, fz[1]), 'Spine'),
            ('F' + S + '_Lower', (fx * s * 1.02, fy - 0.03, fz[1]), (fx * s, fy - 0.06, fz[2]), 'F' + S + '_Upper'),
            ('F' + S + '_Paw', (fx * s, fy - 0.06, fz[2]), (fx * s, fy - 0.06 - paw[3] * 1.5, paw[2] * 0.5), 'F' + S + '_Lower'),
        ]
        if straight:
            bones += [
                ('B' + S + '_Thigh', (bx * s, by, bzs[0]), (bx * s * 1.01, by + 0.02, bzs[1]), 'Hips'),
                ('B' + S + '_Shin', (bx * s * 1.01, by + 0.02, bzs[1]), (bx * s, by + 0.04, paw[2] * 1.2), 'B' + S + '_Thigh'),
                ('B' + S + '_Paw', (bx * s, by + 0.04, paw[2] * 1.2), (bx * s, by + 0.04 - paw[3], paw[2] * 0.5), 'B' + S + '_Shin'),
            ]
        else:
            bones += [
                ('B' + S + '_Thigh', (bx * s, by, bzs[0]), (bx * s * 1.05, by - 0.15, bzs[1]), 'Hips'),
                ('B' + S + '_Shin', (bx * s * 1.05, by - 0.15, bzs[1]), (bx * s * 0.92, by + 0.09, bzs[3]), 'B' + S + '_Thigh'),
                ('B' + S + '_Paw', (bx * s * 0.92, by + 0.09, bzs[3]), (bx * s * 0.92, by - paw[3] * 0.5, paw[2] * 0.5), 'B' + S + '_Shin'),
            ]
    bones = [('Hips', (0, hy + 0.1, bz), (0, mid, bz + 0.02), None),
             ('Spine', (0, mid, bz + 0.02), (0, cy - 0.05, bz + 0.05), 'Hips')] + bones
    return parts, bones

def tail_chain(name_prefix, pts, radii, n_bones=None, parent='Hips'):
    """tube along pts + matching bone chain (one bone per segment)."""
    t = tube(name_prefix, pts, radii)
    bones = []; prev = parent
    for i in range(len(pts) - 1):
        nm = f'{name_prefix}{i+1}'
        bones.append((nm, pts[i], pts[i + 1], prev)); prev = nm
    return t, bones
