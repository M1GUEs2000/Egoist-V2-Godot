# Generador de arboles con hojas billboard estilo tutorial (Eduardo Schildt, MIT).
# Correr dentro de Blender 5.x (Text Editor > Run, o cargarlo como texto y run_script por MCP).
#
# Cada arbol = SM_Arbol_<Nombre> (empty) con tres hijos:
#   _Tronco : tronco + ramas, corteza 256 px (assets/textures/corteza/).
#   _Hojas  : esferas de quads deformadas, TODAS las caras separadas y UV 0..1 por cara. El shader
#             tree_leaves.gdshader las vuelve tarjetas de frente a camara. Normales custom de "bola"
#             (mezcla blob + centro de copa) para que la luz vea una masa redonda.
#   _Raices : DISENO de referencia. En Godot las raices se generan al colocar el arbol y se pegan al
#             terreno; esta malla define su forma (cantidad, largo, grosor, caida).
# Vertex color FLOAT por esquina: R = peso de flexion hacia el sol (0 base -> 1 punta, ^1.5; la copa
# usa el centro de la cara para que la tarjeta se mueva rigida; las raices van en 0), G = azar por
# tarjeta. El tronco baja 0.8 m bajo el origen para no flotar en pendientes.
import bpy, bmesh, math
from mathutils import Vector, noise

PROJECT = r"C:/Users/Tutupa/Documents/Proyectos/Egoist/Godot/egoist-v-2/"
LEAF_PNG = PROJECT + "world/stylized_2/tutorial/Assets/Textures/leaf_alpha.png"
BARKS = {  # nombre -> (png, alto/ancho de la textura)
    "sauce": ("assets/textures/corteza/corteza_sauce_256.png", 1.0),
    "sicomoro": ("assets/textures/corteza/corteza_sicomoro_256.png", 2.0),
    "musgo": ("assets/textures/corteza/corteza_musgo_256.png", 1.0),
}
FACE_SIZE = 0.55   # largo aproximado de una cara de copa (m); el tutorial ronda 0.45
SIDES = 7          # lados del tronco
BEND_POWER = 1.5
TAU = math.tau


def h01(s):
    x = math.sin(s * 12.9898 + 78.233) * 43758.5453
    return x - math.floor(x)


def polar(a, r, z):
    return (math.cos(a) * r, math.sin(a) * r, z)


def bezier(p0, p1, p2, n):
    p0, p1, p2 = Vector(p0), Vector(p1), Vector(p2)
    return [tuple((1 - t) ** 2 * p0 + 2 * (1 - t) * t * p1 + t * t * p2)
            for t in (i / (n - 1) for i in range(n))]


def taper(r0, r1, n):
    return [r0 + (r1 - r0) * i / (n - 1) for i in range(n)]


# ---------------------------------------------------------------- variantes
def v_retorcido():
    n = 9
    pts = [(0, 0, -0.8)] + [polar(t * 2.6 * math.pi, 0.75 * math.sin(math.pi * t) + 0.05 * t, t * 6.2)
                            for t in (i / (n - 1) for i in range(n))]
    trunk = (pts, taper(0.5, 0.14, len(pts)))
    top = Vector(pts[-1])
    side_a, side_b = top + Vector((1.6, 0.6, 0.6)), top + Vector((-1.2, 1.4, 0.2))
    mid = Vector(pts[6])
    branches = [(bezier(pts[-3], top + Vector((0.8, 0.2, 0.2)), side_a, 4), taper(0.16, 0.07, 4)),
                (bezier(pts[-3], top + Vector((-0.6, 0.6, 0.0)), side_b, 4), taper(0.15, 0.06, 4)),
                (bezier(mid, mid + Vector((-1.0, -0.6, 0.3)), mid + Vector((-1.9, -1.2, 0.9)), 4), taper(0.14, 0.06, 4))]
    blobs = [(tuple(top + Vector((0, 0, 0.7))), (1.7, 1.7, 1.25)),
             (tuple(side_a + Vector((0.3, 0.1, 0.3))), (1.15, 1.15, 0.85)),
             (tuple(side_b + Vector((-0.2, 0.2, 0.3))), (1.05, 1.05, 0.8)),
             (tuple(mid + Vector((-2.1, -1.3, 1.2))), (0.95, 0.95, 0.7))]
    return dict(bark="musgo", trunk=trunk, branches=branches, blobs=blobs, roots=5, root_len=1.9)


def v_candelabro():
    trunk = ([(0, 0, -0.8), (0, 0, 0), (0.05, 0, 1.2), (0, 0.04, 2.3)], [0.48, 0.45, 0.4, 0.34])
    branches, blobs = [], []
    for k in range(4):
        a = 0.4 + k * TAU / 4
        r_out = 1.7 + 0.3 * h01(k)
        top_z = 5.4 + 0.8 * h01(k + 9)
        pts = bezier((0, 0, 2.0), polar(a, r_out * 1.1, 2.4), polar(a, r_out, top_z), 6)
        branches.append((pts, taper(0.24, 0.09, 6)))
        blobs.append((polar(a, r_out, top_z + 1.0), (0.95, 0.95, 1.7)))
    blobs.append(((0, 0, 3.4), (0.9, 0.9, 0.7)))
    return dict(bark="sicomoro", trunk=trunk, branches=branches, blobs=blobs, roots=5, root_len=1.8)


def v_nube():
    pts = [(0, 0, -0.8), (0, 0, 0), (0.6, 0, 1.5), (-0.4, 0.3, 3.0), (0.3, -0.2, 4.4), (0, 0, 5.4)]
    trunk = (pts, [0.42, 0.4, 0.33, 0.26, 0.18, 0.12])
    ends = [(2.6, 0.4, 2.1), (-2.7, 0.9, 3.5), (1.9, -1.8, 4.9)]
    branches = []
    for p, e in zip((pts[2], pts[3], pts[4]), ends):
        pv, ev = Vector(p), Vector(e)
        mid = pv.lerp(ev, 0.5) + Vector((0, 0, -0.3))
        branches.append((bezier(p, tuple(mid), e, 4), taper(0.17, 0.07, 4)))
    blobs = [((e[0], e[1], e[2] + 0.35), (1.55, 1.35, 0.5)) for e in ends]
    blobs.append(((0, 0, 5.85), (1.35, 1.35, 0.6)))
    return dict(bark="sicomoro", trunk=trunk, branches=branches, blobs=blobs, roots=4, root_len=1.6)


def v_lloron():
    trunk = ([(0, 0, -0.8), (0, 0, 0), (0.2, 0, 2.0), (0, 0.1, 3.6)], [0.55, 0.5, 0.42, 0.3])
    branches, blobs = [], []
    for k in range(6):
        a = k * TAU / 6 + 0.25
        pts = bezier((0, 0.05, 3.4), polar(a, 1.6, 5.1), polar(a, 3.0, 4.1), 6)
        branches.append((pts, taper(0.17, 0.06, 6)))
        blobs.append((polar(a, 3.05 + 0.2 * h01(k), 2.9), (0.85, 0.85, 1.75)))
    blobs.append(((0, 0, 4.9), (2.1, 2.1, 1.05)))
    return dict(bark="sauce", trunk=trunk, branches=branches, blobs=blobs, roots=6, root_len=2.2)


def v_baobab():
    trunk = ([(0, 0, -0.8), (0, 0, 0), (0, 0, 1.0), (0.05, 0, 2.5), (0, 0.05, 4.0), (0, 0, 5.0)],
             [1.0, 1.05, 1.15, 1.0, 0.62, 0.45])
    branches, blobs = [], []
    for k in range(5):
        a = k * TAU / 5 + 0.6
        tip = polar(a, 1.7 + 0.3 * h01(k + 3), 6.0 + 0.4 * h01(k + 7))
        branches.append((bezier(polar(a, 0.2, 4.7), polar(a, 1.0, 5.1), tip, 4), taper(0.3, 0.12, 4)))
        blobs.append(((tip[0], tip[1], tip[2] + 0.45), (1.0, 1.0, 0.6)))
    blobs.append(((0, 0, 5.8), (1.25, 1.25, 0.6)))
    return dict(bark="musgo", trunk=trunk, branches=branches, blobs=blobs, roots=7, root_len=1.7)


def v_acantilado():
    pts = [(0, 0, -0.8), (0, 0, 0), (0.6, 0, 1.5), (1.6, 0, 2.8), (2.9, 0.2, 3.6), (4.0, 0.3, 4.0)]
    trunk = (pts, [0.42, 0.4, 0.33, 0.27, 0.2, 0.13])
    branches = [(bezier(pts[3], (1.4, 0.3, 4.4), (1.0, 0.4, 5.6), 4), taper(0.2, 0.09, 4)),
                (bezier(pts[4], (2.8, -0.5, 4.2), (2.5, -1.0, 4.5), 3), taper(0.12, 0.06, 3))]
    blobs = [((4.5, 0.3, 4.6), (1.6, 1.4, 1.1)), ((1.0, 0.4, 6.3), (1.4, 1.4, 1.2)),
             ((2.4, -1.1, 4.9), (0.9, 0.9, 0.7))]
    return dict(bark="musgo", trunk=trunk, branches=branches, blobs=blobs, roots=5, root_len=2.4)


VARIANTS = {
    "Retorcido": v_retorcido, "Candelabro": v_candelabro, "Nube": v_nube,
    "Lloron": v_lloron, "Baobab": v_baobab, "Acantilado": v_acantilado,
}


# ---------------------------------------------------------------- geometria
class MeshData:
    def __init__(self):
        self.verts, self.faces, self.uvs, self.cols, self.normals, self.bend_z = [], [], [], [], [], []

    def add_face(self, cos, uvs, normals=None, bend_z=None, rand=0.0):
        base = len(self.verts)
        self.verts.extend(cos)
        self.faces.append(tuple(range(base, base + len(cos))))
        self.uvs.extend(uvs)
        self.normals.extend(normals or [None] * len(cos))
        for co in cos:
            self.bend_z.append(bend_z if bend_z is not None else co.z)
            self.cols.append(rand)


def tube(md, pts, radii, seed, v_aspect=1.0, bend_z=None):
    pts = [Vector(p) for p in pts]
    rings, length, prev_n = [], 0.0, None
    for i, p in enumerate(pts):
        t = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
        if prev_n is None:
            ref = Vector((1, 0, 0)) if abs(t.x) < 0.9 else Vector((0, 1, 0))
            n = t.cross(ref).normalized()
        else:  # transporte paralelo: sin giros bruscos en ramas curvas
            n = (prev_n - t * prev_n.dot(t)).normalized()
        prev_n = n
        b = t.cross(n).normalized()
        if i > 0:
            length += (p - pts[i - 1]).length
        ring = []
        for j in range(SIDES + 1):
            a = TAU * j / SIDES
            wob = 1.0 + 0.1 * noise.noise(Vector((p.z * 1.3 + p.x, j * 0.7, seed)))
            ring.append((p + (n * math.cos(a) + b * math.sin(a)) * radii[i] * wob, j / SIDES, length))
        rings.append(ring)
    circ = TAU * max(radii[0], 0.25)
    for i in range(len(rings) - 1):
        for j in range(SIDES):
            q = [rings[i][j], rings[i][j + 1], rings[i + 1][j + 1], rings[i + 1][j]]
            md.add_face([c[0] for c in q], [(c[1], c[2] / (circ * v_aspect)) for c in q], bend_z=bend_z)


def roots(md, trunk_r, count, length, seed, v_aspect):
    """Raices gruesas que nacen del tronco ~1 m arriba, se abren en codo hacia el suelo y se hunden.
    Pocas y desparejas: una o dos largas, el resto cortas, para que no lea como estrella."""
    for k in range(count):
        a = TAU * k / count + 0.6 * (h01(seed * 31 + k) - 0.5)
        ln = length * (0.45 + 0.75 * h01(seed * 17 + k) ** 1.5)
        r0 = trunk_r * (0.5 + 0.15 * h01(seed + k))
        lateral = 0.5 * (h01(seed * 5 + k) - 0.5)
        n = 7
        pts, radii = [], []
        for i in range(n):
            t = i / (n - 1)
            reach = trunk_r * (0.35 + 0.65 * min(t * 3.0, 1.0)) + ln * t
            z = 1.0 * (1 - min(t * 1.6, 1.0)) ** 2 + 0.06 - 0.36 * t * t  # codo pegado al suelo
            pts.append(polar(a + lateral * t * t, reach, z))
            radii.append(r0 * (1 - t) ** 0.8 + 0.04)
        tube(md, pts, radii, seed * 13 + k, v_aspect, bend_z=0.0)


def blob(md, center, radii, seed, canopy_center):
    center, radii = Vector(center), Vector(radii)
    cuts = max(1, round(max(radii) * math.pi / 2 / FACE_SIZE) - 1)
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=2.0)
    bmesh.ops.subdivide_edges(bm, edges=bm.edges[:], cuts=cuts, use_grid_fill=True)
    off = Vector((seed * 3.1, seed * 1.7, seed * 2.3))
    for v in bm.verts:
        d = v.co.normalized()
        disp = 1.0 + 0.2 * noise.noise(d * 1.6 + off)
        v.co = Vector((d.x * radii.x, d.y * radii.y, d.z * radii.z)) * disp + center
    for fi, f in enumerate(bm.faces):
        cos = [v.co.copy() for v in f.verts]
        uvs = [(0, 0), (1, 0), (1, 1), (0, 1)] if len(cos) == 4 else [(0, 0), (1, 0), (0.5, 1)]
        nrm = []
        for co in cos:
            rel = co - center
            g = Vector((rel.x / radii.x ** 2, rel.y / radii.y ** 2, rel.z / radii.z ** 2)).normalized()
            c = (co - canopy_center).normalized()
            nrm.append((g * 0.6 + c * 0.4).normalized())
        md.add_face(cos, uvs, nrm, bend_z=f.calc_center_median().z, rand=h01(seed * 100 + fi))
    bm.free()


# ---------------------------------------------------------------- materiales
def leaves_material():
    mat = bpy.data.materials.get("Hojas") or bpy.data.materials.new("Hojas")
    nt = mat.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    tex = nt.nodes.new("ShaderNodeTexImage")
    tex.image = bpy.data.images.load(LEAF_PNG, check_existing=True)
    sep = nt.nodes.new("ShaderNodeSeparateColor")
    gt = nt.nodes.new("ShaderNodeMath"); gt.operation = "GREATER_THAN"; gt.inputs[1].default_value = 0.5
    diff = nt.nodes.new("ShaderNodeBsdfDiffuse")
    s2r = nt.nodes.new("ShaderNodeShaderToRGB")
    ramp = nt.nodes.new("ShaderNodeValToRGB")
    ramp.color_ramp.interpolation = "CONSTANT"
    e = ramp.color_ramp.elements
    e[0].position, e[0].color = 0.0, (0.035, 0.14, 0.02, 1)
    e[1].position, e[1].color = 0.12, (0.07, 0.27, 0.03, 1)
    e.new(0.35).color = (0.12, 0.42, 0.045, 1)
    e.new(0.7).color = (0.25, 0.6, 0.09, 1)
    emis = nt.nodes.new("ShaderNodeEmission")
    transp = nt.nodes.new("ShaderNodeBsdfTransparent")
    mix = nt.nodes.new("ShaderNodeMixShader")
    nt.links.new(tex.outputs["Color"], sep.inputs[0])
    nt.links.new(sep.outputs[0], gt.inputs[0])
    nt.links.new(diff.outputs[0], s2r.inputs[0])
    nt.links.new(s2r.outputs["Color"], ramp.inputs["Fac"])
    nt.links.new(ramp.outputs["Color"], emis.inputs["Color"])
    nt.links.new(gt.outputs[0], mix.inputs["Fac"])
    nt.links.new(transp.outputs[0], mix.inputs[1])
    nt.links.new(emis.outputs[0], mix.inputs[2])
    nt.links.new(mix.outputs[0], out.inputs["Surface"])
    mat.surface_render_method = "DITHERED"
    return mat


def bark_material(key):
    name = "Corteza_" + key
    mat = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    nt = mat.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    tex = nt.nodes.new("ShaderNodeTexImage")
    tex.image = bpy.data.images.load(PROJECT + BARKS[key][0], check_existing=True)
    tex.interpolation = "Closest"  # 256 px sin filtrar: look low-poly
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.inputs["Roughness"].default_value = 1.0
    nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    nt.links.new(bsdf.outputs[0], out.inputs["Surface"])
    return mat


def to_object(name, md, coll, mat, top, custom_normals):
    me = bpy.data.meshes.get(name)
    if me is None:
        me = bpy.data.meshes.new(name)
    else:
        me.clear_geometry()
        for a in [a.name for a in me.color_attributes]:
            me.color_attributes.remove(me.color_attributes[a])
    me.from_pydata([tuple(v) for v in md.verts], [], md.faces)
    me.update()
    uv = me.uv_layers[0] if me.uv_layers else me.uv_layers.new(name="UVMap")
    for li, loop in enumerate(me.loops):
        uv.data[li].uv = md.uvs[loop.vertex_index]
    col = me.color_attributes.new("bend", "FLOAT_COLOR", "CORNER")
    for li, loop in enumerate(me.loops):
        vi = loop.vertex_index
        w = min(max(md.bend_z[vi] / top, 0.0), 1.0) ** BEND_POWER
        col.data[li].color = (w, md.cols[vi], 0.0, 1.0)
    me.color_attributes.active_color = col
    me.polygons.foreach_set("use_smooth", [True] * len(me.polygons))
    if custom_normals:
        me.normals_split_custom_set([md.normals[l.vertex_index] for l in me.loops])
    me.materials.clear()
    me.materials.append(mat)
    ob = bpy.data.objects.get(name) or bpy.data.objects.new(name, me)
    ob.data = me
    if ob.name not in coll.objects:
        coll.objects.link(ob)
    return ob


def build(spacing=14.0, clear_old=True):
    coll = bpy.data.collections.get("Arboles_Hojas")
    if coll is None:
        coll = bpy.data.collections.new("Arboles_Hojas")
        bpy.context.scene.collection.children.link(coll)
    if clear_old:  # solo lo que genera este script
        for ob in list(coll.objects):
            if ob.name.startswith("SM_Arbol_"):
                data = ob.data
                bpy.data.objects.remove(ob)
                if data is not None and data.users == 0:
                    bpy.data.meshes.remove(data)
    leaves_mat = leaves_material()
    report = {}
    for idx, (vname, fn) in enumerate(VARIANTS.items()):
        spec = fn()
        seed = idx + 1
        aspect = BARKS[spec["bark"]][1]
        bark = bark_material(spec["bark"])
        trunk = MeshData()
        tube(trunk, *spec["trunk"], seed, aspect)
        for bi, (pts, radii) in enumerate(spec["branches"]):
            tube(trunk, pts, radii, seed * 10 + bi, aspect)
        root_md = MeshData()
        roots(root_md, spec["trunk"][1][1], spec["roots"], spec["root_len"], seed, aspect)
        vols = [r[0] * r[1] * r[2] for _, r in spec["blobs"]]
        canopy_center = sum((Vector(c) * v for (c, _), v in zip(spec["blobs"], vols)), Vector()) / sum(vols)
        leaves = MeshData()
        for bi, (c, r) in enumerate(spec["blobs"]):
            blob(leaves, c, r, seed * 7 + bi, canopy_center)
        top = max(v.z for v in leaves.verts)
        root_name = "SM_Arbol_" + vname
        root = bpy.data.objects.new(root_name, None)
        coll.objects.link(root)
        root.location = (idx * spacing, 0, 0)
        parts = [to_object(root_name + "_Tronco", trunk, coll, bark, top, False),
                 to_object(root_name + "_Hojas", leaves, coll, leaves_mat, top, True),
                 to_object(root_name + "_Raices", root_md, coll, bark, top, False)]
        for ob in parts:
            ob.parent = root
            ob.location = (0, 0, 0)
        report[vname] = dict(bark=spec["bark"], height=round(top, 2), leaf_cards=len(leaves.faces),
                             trunk_tris=2 * len(trunk.faces), root_tris=2 * len(root_md.faces))
    return report


def preview(offset_y=-16.0, lean_max=1.8, leaves_scale=1.0):
    """Copia lo generado con las tarjetas de frente a la camara activa y la flexion hacia `Sol`."""
    sc = bpy.context.scene
    cam, sun = sc.camera, bpy.data.objects["Sol"]
    right = cam.matrix_world.col[0].xyz.normalized()
    up = cam.matrix_world.col[1].xyz.normalized()
    to_sun = sun.matrix_world.col[2].xyz
    h = Vector((to_sun.x, to_sun.y, 0.0))
    lean, hdir = lean_max * h.length, h.normalized()
    pc = bpy.data.collections.get("Preview_Godot")
    if pc is None:
        pc = bpy.data.collections.new("Preview_Godot")
        sc.collection.children.link(pc)
    for o in list(pc.objects):
        m = o.data
        bpy.data.objects.remove(o)
        bpy.data.meshes.remove(m)
    for root in [o for o in bpy.data.objects if o.type == "EMPTY" and o.name.startswith("SM_Arbol_")]:
        for child in root.children:
            me = child.data.copy()
            me.name = child.name + "_preview"
            bend, uv = me.color_attributes["bend"], me.uv_layers[0]
            is_leaves = child.name.endswith("_Hojas")
            newco = [None] * len(me.vertices)
            for li, loop in enumerate(me.loops):
                vi = loop.vertex_index
                if newco[vi] is not None:
                    continue
                co = me.vertices[vi].co.copy()
                if is_leaves:
                    u, v = uv.data[li].uv
                    co += (right * (2 * v - 1) + up * (2 * u - 1)) / math.sqrt(3) * leaves_scale
                co += hdir * lean * bend.data[li].color[0]
                newco[vi] = co
            for vi, co in enumerate(newco):
                me.vertices[vi].co = co
            ob = bpy.data.objects.new(child.name + "_preview", me)
            pc.objects.link(ob)
            ob.location = root.location + Vector((0, offset_y, 0))
    return len(pc.objects)


RESULT = build()
print(RESULT)
