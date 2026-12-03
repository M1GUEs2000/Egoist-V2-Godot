# Convierte los arboles que Tutupa modela a mano en arboles con hojas billboard (tecnica del
# tutorial de Eduardo Schildt, MIT). Correr dentro de Blender 5.x sobre arboles_hojas.blend.
#
# Convencion de la escena:
#   - Tronco: cualquier malla con el origen en la base (Z arriba). Es el arbol.
#   - Copas: icoesferas (nombre "Icosphere*" o "Copa*"). Marcan donde van las hojas y de que
#     tamano/forma: se respeta posicion, escala no uniforme y rotacion. Van hijas del tronco o, si no
#     tienen padre, se asignan al tronco mas cercano.
# Por cada tronco genera, como hijos del tronco:
#   <Tronco>_Hojas  : esferas de quads con todas las caras separadas y UV 0..1 por cara; normales de
#                     "bola" (forma de la copa + centro de todas las copas). tree_leaves.gdshader las
#                     vuelve tarjetas de frente a camara.
#   <Tronco>_Raices : diseno de raices desde la base (en Godot se rehacen pegadas al terreno).
# Y escribe en el tronco el atributo "bend" (FLOAT_COLOR por esquina): R = peso de flexion hacia el
# sol ((z/alto)^1.5, la copa usa el centro de la cara para moverse rigida), G = azar por tarjeta.
# Las icoesferas quedan en wireframe y sin render: se pueden mover y volver a correr el script.
import bpy, bmesh, math
from mathutils import Vector, Matrix, noise

CANOPY_MODE = "monton"  # "monton": hojas grandes sueltas dentro de la icoesfera | "bola": cascara de quads
FACE_SIZE = 0.55   # modo bola: largo aproximado de una cara (m)
LEAF_SPACING = 0.75  # modo monton: distancia media entre hojas (m); mas chico = mas hojas
# Vista previa en Blender: modificador "Preview_Godot" (grupo Preview_Billboard_Godot) que agranda y gira
# las hojas hacia el objeto Camera como el shader. Igual a leaf_half_size del .tres. APAGARLO antes de exportar.
PREVIEW_HALF_SIZE = 0.6
LEAF_CARD = 0.25    # modo monton: medio lado de la tarjeta real; el billboard del shader la agranda
BEND_POWER = 1.5
NOISE_AMOUNT = 0.2
ROOT_COUNT = 5
ROOT_LENGTH = 2.0
ROOT_SIDES = 6
LEAF_PNG = r"C:/Users/Tutupa/Documents/Proyectos/Egoist/Godot/egoist-v-2/world/stylized_2/tutorial/Assets/Textures/leaf_alpha.png"
# Atlas de hojas con textura (ramitas de musgo de 128 px, 4x2 celdas). Cada tarjeta elige una celda
# con su azar (G del atlas "bend") y la guarda en un segundo UV "UVAtlas": el UV 0..1 de la tarjeta
# sigue libre para el billboard del shader. None = hojas de color plano con leaf_alpha.png.
LEAF_ATLAS = r"C:/Users/Tutupa/Documents/Proyectos/Egoist/Godot/egoist-v-2/assets/textures/hojas/hojas_helecho_atlas_128.png"
ATLAS_GRID = (4, 2)
SKIP_PREFIXES = ("Suelo",)
TAU = math.tau


def h01(s):
    x = math.sin(s * 12.9898 + 78.233) * 43758.5453
    return x - math.floor(x)


def is_canopy(ob):
    return ob.type == "MESH" and ob.name.startswith(("Icosphere", "Copa"))


def is_generated(ob):
    return ob.name.endswith(("_Hojas", "_Raices")) or "_preview" in ob.name


class MeshData:
    def __init__(self):
        self.verts, self.faces, self.uvs, self.rand, self.normals, self.bend_z = [], [], [], [], [], []

    def add_face(self, cos, uvs, normals=None, bend_z=None, rand=0.0):
        base = len(self.verts)
        self.verts.extend(cos)
        self.faces.append(tuple(range(base, base + len(cos))))
        self.uvs.extend(uvs)
        self.normals.extend(normals or [None] * len(cos))
        for co in cos:
            self.bend_z.append(co.z if bend_z is None else bend_z)
            self.rand.append(rand)


def canopy(md, m, seed, canopy_center):
    """m: matriz de la esfera unitaria al espacio del tronco (incluye escala/rotacion de la copa)."""
    lin = m.to_3x3()
    radius = max(lin.col[0].length, lin.col[1].length, lin.col[2].length)
    nrm_m = lin.inverted_safe().transposed()
    center = m.translation
    cuts = max(1, round(radius * math.pi / 2 / FACE_SIZE) - 1)
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=2.0)
    bmesh.ops.subdivide_edges(bm, edges=bm.edges[:], cuts=cuts, use_grid_fill=True)
    off = Vector((seed * 3.1, seed * 1.7, seed * 2.3))
    unit = {}
    for v in bm.verts:
        d = v.co.normalized()
        unit[v.index] = d
        v.co = m @ (d * (1.0 + NOISE_AMOUNT * noise.noise(d * 1.6 + off)))
    for fi, f in enumerate(bm.faces):
        cos = [v.co.copy() for v in f.verts]
        uvs = [(0, 0), (1, 0), (1, 1), (0, 1)] if len(cos) == 4 else [(0, 0), (1, 0), (0.5, 1)]
        nrm = [((nrm_m @ unit[v.index]).normalized() * 0.6 + (v.co - canopy_center).normalized() * 0.4).normalized()
               for v in f.verts]
        md.add_face(cos, uvs, nrm, bend_z=f.calc_center_median().z, rand=h01(seed * 100 + fi))
    bm.free()


def monton(md, m, seed, canopy_center):
    """Copa como monton de hojas grandes sueltas: puntos repartidos DENTRO de la icoesfera (cargados
    hacia afuera), cada uno una tarjeta. La forma de bola no se lee: lo que se ve es el amontonado.
    El tamano en pantalla lo pone el shader (leaves_scale); aca la tarjeta solo varia un poco."""
    lin = m.to_3x3()
    nrm_m = lin.inverted_safe().transposed()
    volume = abs(lin.determinant()) * 4.18879
    count = max(6, round(volume / LEAF_SPACING ** 3))
    for k in range(count):
        s = seed * 1000 + k * 7
        z = 2 * h01(s) - 1
        a = TAU * h01(s + 1)
        d = Vector((math.sqrt(1 - z * z) * math.cos(a), math.sqrt(1 - z * z) * math.sin(a), z))
        r = 0.35 + 0.65 * h01(s + 2) ** 0.5            # mas hojas en la cascara que en el centro
        p = m @ (d * r)
        az, el = TAU * h01(s + 3), (h01(s + 4) - 0.5) * math.pi
        nrm_card = Vector((math.cos(el) * math.cos(az), math.cos(el) * math.sin(az), math.sin(el)))
        t1 = nrm_card.orthogonal().normalized()
        t2 = nrm_card.cross(t1).normalized()
        half = LEAF_CARD * (0.7 + 0.6 * h01(s + 5))
        cos = [p - t1 * half - t2 * half, p + t1 * half - t2 * half, p + t1 * half + t2 * half, p - t1 * half + t2 * half]
        n = ((nrm_m @ d).normalized() * 0.6 + (p - canopy_center).normalized() * 0.4).normalized()
        md.add_face(cos, [(0, 0), (1, 0), (1, 1), (0, 1)], [n] * 4, bend_z=p.z, rand=h01(s + 6))


def tube(md, pts, radii, seed, v_aspect):
    pts = [Vector(p) for p in pts]
    rings, length, prev_n = [], 0.0, None
    for i, p in enumerate(pts):
        t = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
        if prev_n is None:
            ref = Vector((1, 0, 0)) if abs(t.x) < 0.9 else Vector((0, 1, 0))
            n = t.cross(ref).normalized()
        else:
            n = (prev_n - t * prev_n.dot(t)).normalized()
        prev_n = n
        b = t.cross(n).normalized()
        if i > 0:
            length += (p - pts[i - 1]).length
        ring = []
        for j in range(ROOT_SIDES + 1):
            a = TAU * j / ROOT_SIDES
            wob = 1.0 + 0.1 * noise.noise(Vector((p.z * 1.3 + p.x, j * 0.7, seed)))
            ring.append((p + (n * math.cos(a) + b * math.sin(a)) * radii[i] * wob, j / ROOT_SIDES, length))
        rings.append(ring)
    circ = TAU * max(radii[0], 0.25)
    for i in range(len(rings) - 1):
        for j in range(ROOT_SIDES):
            q = [rings[i][j], rings[i][j + 1], rings[i + 1][j + 1], rings[i + 1][j]]
            md.add_face([c[0] for c in q], [(c[1], c[2] / (circ * v_aspect)) for c in q], bend_z=0.0)


def roots(md, trunk_r, seed, v_aspect):
    for k in range(ROOT_COUNT):
        a = TAU * k / ROOT_COUNT + 0.6 * (h01(seed * 31 + k) - 0.5)
        ln = ROOT_LENGTH * (0.45 + 0.75 * h01(seed * 17 + k) ** 1.5)
        r0 = trunk_r * (0.5 + 0.15 * h01(seed + k))
        lateral = 0.5 * (h01(seed * 5 + k) - 0.5)
        pts, radii = [], []
        for i in range(7):
            t = i / 6
            reach = trunk_r * (0.35 + 0.65 * min(t * 3.0, 1.0)) + ln * t
            z = 1.0 * (1 - min(t * 1.6, 1.0)) ** 2 + 0.06 - 0.36 * t * t
            aa = a + lateral * t * t
            pts.append((math.cos(aa) * reach, math.sin(aa) * reach, z))
            radii.append(r0 * (1 - t) ** 0.8 + 0.04)
        tube(md, pts, radii, seed * 13 + k, v_aspect)


def leaves_material():
    mat = bpy.data.materials.get("Hojas")
    if mat is not None:
        return mat
    mat = bpy.data.materials.new("Hojas")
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


def atlas_material():
    """Hojas con la textura del atlas: el color sale de la ramita y la luz la pone en escalones
    (cel) multiplicando; alpha recortado de la misma textura."""
    mat = bpy.data.materials.get("Hojas_Atlas") or bpy.data.materials.new("Hojas_Atlas")
    nt = mat.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    uvn = nt.nodes.new("ShaderNodeUVMap"); uvn.uv_map = "UVAtlas"
    tex = nt.nodes.new("ShaderNodeTexImage")
    tex.image = bpy.data.images.load(LEAF_ATLAS, check_existing=True)
    tex.interpolation = "Closest"
    gt = nt.nodes.new("ShaderNodeMath"); gt.operation = "GREATER_THAN"; gt.inputs[1].default_value = 0.5
    diff = nt.nodes.new("ShaderNodeBsdfDiffuse")
    s2r = nt.nodes.new("ShaderNodeShaderToRGB")
    ramp = nt.nodes.new("ShaderNodeValToRGB")
    ramp.color_ramp.interpolation = "CONSTANT"
    e = ramp.color_ramp.elements
    e[0].position, e[0].color = 0.0, (0.35, 0.35, 0.35, 1)
    e[1].position, e[1].color = 0.12, (0.6, 0.6, 0.6, 1)
    e.new(0.35).color = (0.85, 0.85, 0.85, 1)
    e.new(0.7).color = (1.1, 1.1, 1.1, 1)
    mul = nt.nodes.new("ShaderNodeMix"); mul.data_type = "RGBA"; mul.blend_type = "MULTIPLY"
    mul.inputs["Factor"].default_value = 1.0
    emis = nt.nodes.new("ShaderNodeEmission")
    transp = nt.nodes.new("ShaderNodeBsdfTransparent")
    mix = nt.nodes.new("ShaderNodeMixShader")
    nt.links.new(uvn.outputs[0], tex.inputs["Vector"])
    nt.links.new(tex.outputs["Alpha"], gt.inputs[0])
    nt.links.new(diff.outputs[0], s2r.inputs[0])
    nt.links.new(s2r.outputs["Color"], ramp.inputs["Fac"])
    nt.links.new(tex.outputs["Color"], mul.inputs["A"])
    nt.links.new(ramp.outputs["Color"], mul.inputs["B"])
    nt.links.new(mul.outputs["Result"], emis.inputs["Color"])
    nt.links.new(gt.outputs[0], mix.inputs["Fac"])
    nt.links.new(transp.outputs[0], mix.inputs[1])
    nt.links.new(emis.outputs[0], mix.inputs[2])
    nt.links.new(mix.outputs[0], out.inputs["Surface"])
    mat.surface_render_method = "DITHERED"
    return mat


def add_atlas_uv(me, md):
    cols, rows = ATLAS_GRID
    cells = cols * rows
    uv2 = me.uv_layers.new(name="UVAtlas")
    for li, loop in enumerate(me.loops):
        vi = loop.vertex_index
        cell = min(int(md.rand[vi] * cells), cells - 1)
        cx, cy = cell % cols, cell // cols
        u, v = md.uvs[vi]
        uv2.data[li].uv = ((cx + u) / cols, 1.0 - (cy + 1 - v) / rows)  # fila 0 = arriba de la imagen


def bark_aspect(mat):
    """alto/ancho de la textura de corteza del material (2 para el sicomoro 256x512)."""
    if mat and mat.node_tree:
        for n in mat.node_tree.nodes:
            if n.type == "TEX_IMAGE" and n.image and n.image.size[0]:
                return n.image.size[1] / n.image.size[0]
    return 1.0


def set_bend(me, bend_z, rand, top):
    if "bend" in me.color_attributes:
        me.color_attributes.remove(me.color_attributes["bend"])
    col = me.color_attributes.new("bend", "FLOAT_COLOR", "CORNER")
    for li, loop in enumerate(me.loops):
        vi = loop.vertex_index
        w = min(max(bend_z[vi] / top, 0.0), 1.0) ** BEND_POWER
        col.data[li].color = (w, rand[vi], 0.0, 1.0)
    me.color_attributes.active_color = col


def write_object(name, md, parent, mat, top, custom_normals):
    old = bpy.data.objects.get(name)
    if old is not None:
        data = old.data
        bpy.data.objects.remove(old)
        if data is not None and data.users == 0:
            bpy.data.meshes.remove(data)
    me = bpy.data.meshes.new(name)
    me.from_pydata([tuple(v) for v in md.verts], [], md.faces)
    me.update()
    uv = me.uv_layers.new(name="UVMap")
    for li, loop in enumerate(me.loops):
        uv.data[li].uv = md.uvs[loop.vertex_index]
    set_bend(me, md.bend_z, md.rand, top)
    me.polygons.foreach_set("use_smooth", [True] * len(me.polygons))
    if custom_normals:
        me.normals_split_custom_set([md.normals[l.vertex_index] for l in me.loops])
    if mat is not None:
        me.materials.append(mat)
    ob = bpy.data.objects.new(name, me)
    for c in parent.users_collection:
        c.objects.link(ob)
    ob.parent = parent
    ob.matrix_parent_inverse = Matrix.Identity(4)
    return ob


def trunk_radius(me):
    """Radio medio del tronco cerca del suelo (z entre -1 y 1.5 respecto del origen)."""
    near = [v.co for v in me.vertices if -1.05 < v.co.z < 1.5]
    if len(near) < 3:
        return 0.35
    cx = sum(c.x for c in near) / len(near)
    cy = sum(c.y for c in near) / len(near)
    return sum(math.hypot(c.x - cx, c.y - cy) for c in near) / len(near)


def run(make_roots=True):
    canopies = [o for o in bpy.context.scene.objects if is_canopy(o)]
    trunks = [o for o in bpy.context.scene.objects
              if o.type == "MESH" and not is_canopy(o) and not is_generated(o)
              and not o.name.startswith(SKIP_PREFIXES)]
    if not trunks or not canopies:
        return "faltan troncos (%d) o icoesferas (%d)" % (len(trunks), len(canopies))
    groups = {t.name: [] for t in trunks}
    for c in canopies:
        if c.parent is not None and c.parent.name in groups:
            groups[c.parent.name].append(c)
        else:
            p = c.matrix_world.translation
            best = min(trunks, key=lambda t: (t.matrix_world.translation.xy - p.xy).length)
            groups[best.name].append(c)
    leaves_mat = atlas_material() if LEAF_ATLAS else leaves_material()
    report = {}
    for ti, trunk in enumerate(trunks):
        cs = groups[trunk.name]
        if not cs:
            continue
        seed = ti + 1
        to_local = trunk.matrix_world.inverted()
        mats = []
        for c in cs:
            r = max((v.co.length for v in c.data.vertices), default=1.0) or 1.0
            mats.append(to_local @ c.matrix_world @ Matrix.Scale(r, 4))
        vols = [abs(m.to_3x3().determinant()) for m in mats]
        canopy_center = sum((m.translation * v for m, v in zip(mats, vols)), Vector()) / sum(vols)
        leaves = MeshData()
        for ci, m in enumerate(mats):
            (monton if CANOPY_MODE == "monton" else canopy)(leaves, m, seed * 7 + ci, canopy_center)
        top = max(v.z for v in leaves.verts)
        hojas = write_object(trunk.name + "_Hojas", leaves, trunk, leaves_mat, top, True)
        if LEAF_ATLAS:
            add_atlas_uv(hojas.data, leaves)
        add_preview(hojas)
        me = trunk.data
        set_bend(me, [v.co.z for v in me.vertices], [0.0] * len(me.vertices), top)
        bark = me.materials[0] if me.materials else None
        root_tris = 0
        if make_roots:
            rmd = MeshData()
            roots(rmd, trunk_radius(me), seed, bark_aspect(bark))
            write_object(trunk.name + "_Raices", rmd, trunk, bark, top, False)
            root_tris = 2 * len(rmd.faces)
        for c in cs:
            c.display_type = "WIRE"
            c.hide_render = True
        report[trunk.name] = dict(copas=len(cs), tarjetas=len(leaves.faces), alto=round(top, 2),
                                  tris_tronco=sum(len(p.vertices) - 2 for p in me.polygons),
                                  tris_raices=root_tris)
    return report


def add_preview(ob):
    ng = bpy.data.node_groups.get("Preview_Billboard_Godot")
    cam = bpy.data.objects.get("Camera")
    if ng is None or cam is None:
        return
    md = ob.modifiers.new("Preview_Godot", "NODES")
    md.node_group = ng
    md.show_render = False
    for it in ng.interface.items_tree:
        if it.name == "Camara":
            md[it.identifier] = cam
        elif it.name == "leaf_half_size":
            md[it.identifier] = PREVIEW_HALF_SIZE


RESULT = run()
print(RESULT)
