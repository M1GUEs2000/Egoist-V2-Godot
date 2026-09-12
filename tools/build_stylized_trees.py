"""Run inside Blender via MCP. Generates three low-poly trees, selected-only GLBs.

Cards use TEXCOORD_1 for width/height; Godot reconstructs each pivot for billboarding.
The SVG is an original vector sprig mask, not an external copyrighted texture.
"""
import bpy
import math
import random
from pathlib import Path
from mathutils import Vector

ROOT = Path('C:/Users/Tutupa/Documents/Proyectos/Egoist/Godot/egoist-v-2')
OUT = ROOT / 'assets/models/stylized_trees'
OUT.mkdir(parents=True, exist_ok=True)


def build_tree(name, seed, height, spread, lean):
    rng = random.Random(seed)
    collection = bpy.data.collections.new('SM_' + name)
    bpy.context.scene.collection.children.link(collection)
    verts, faces = [], []
    cards, card_faces, card_sizes = [], [], []

    def tube(points, radii, sides=7):
        start = len(verts)
        for i, (point, radius) in enumerate(zip(points, radii)):
            tangent = points[min(i + 1, len(points) - 1)] - points[max(i - 1, 0)]
            rotation = tangent.to_track_quat('Z', 'Y')
            for j in range(sides):
                a = j * math.tau / sides
                verts.append(point + rotation @ Vector((math.cos(a)*radius, math.sin(a)*radius, 0)))
        faces.append(tuple(start + j for j in reversed(range(sides))))
        for i in range(len(points) - 1):
            for j in range(sides):
                a = start + i*sides+j
                b = start + i*sides+(j+1)%sides
                faces.append((a, b, b+sides, a+sides))
        faces.append(tuple(start+(len(points)-1)*sides+j for j in range(sides)))

    def card(center, size):
        w, h = size*1.45, size*1.45*rng.uniform(0.85, 1.25)
        idx = len(cards)
        cards.extend([center+Vector((-w/2, 0, -h/2)), center+Vector((w/2, 0, -h/2)),
                      center+Vector((w/2, 0, h/2)), center+Vector((-w/2, 0, h/2))])
        card_faces.append((idx, idx+1, idx+2, idx+3))
        card_sizes.append((w, h))

    trunk = [Vector((lean*(i/7)**1.5, math.sin(i*0.6)*0.10, height*i/7)) for i in range(8)]
    tube(trunk, [0.30*(1-i/8)**1.3+0.015 for i in range(8)], 9)
    for j in range(12):
        t = 0.32 + j/12*0.57
        angle = j*2.39996 + rng.uniform(-0.3, 0.3)
        reach = spread * (0.65 + 0.35*math.sin(t*math.pi)) * (1.0-0.40*t)
        origin = Vector((lean*t**1.5, 0, height*t))
        tip = origin + Vector((math.cos(angle)*reach, math.sin(angle)*reach, height*0.17))
        middle = origin.lerp(tip, 0.50) + Vector((0, 0, -0.20))
        tube([origin, middle, tip], [0.12*(1-t)+0.035, 0.05, 0.012])
        for k in range(3):
            a = angle + (k-1)*0.85
            end = tip + Vector((math.cos(a)*0.65, math.sin(a)*0.65, 0.45+k*0.14))
            tube([middle.lerp(tip, 0.65), end], [0.033, 0.007], 5)
            for n in range(10):
                offset = Vector((rng.gauss(0, 0.42), rng.gauss(0, 0.42), rng.gauss(0, 0.37)))
                card(end + offset, rng.uniform(0.75, 1.20))
    for n in range(35):
        card(trunk[-1] + Vector((rng.gauss(0, 0.42), rng.gauss(0, 0.42), rng.gauss(0, 0.40))), rng.uniform(0.7, 1.1))
    objects = []
    for part, vs, fs in [('Trunk', verts, faces), ('Leaves', cards, card_faces)]:
        mesh = bpy.data.meshes.new(name + '_' + part)
        mesh.from_pydata(vs, [], fs)
        mesh.update()
        obj = bpy.data.objects.new(name + '_' + part, mesh)
        collection.objects.link(obj)
        objects.append(obj)
        mat = bpy.data.materials.new(name + '_' + part)
        mat.diffuse_color = (0.045, 0.026, 0.018, 1) if part == 'Trunk' else (0.19, 0.45, 0.28, 1)
        mat.roughness = 0.8
        mesh.materials.append(mat)
        if part == 'Leaves':
            uv = mesh.uv_layers.new(name='UVMap')
            sizes = mesh.uv_layers.new(name='CardSize')
            for p in mesh.polygons:
                for loop, co in zip(p.loop_indices, [(0,0),(1,0),(1,1),(0,1)]):
                    uv.data[loop].uv = co
                    w, h = card_sizes[p.index]
                    sizes.data[loop].uv = (w, 1-h)
        else:
            for p in mesh.polygons:
                p.use_smooth = True
    bpy.ops.object.select_all(action='DESELECT')
    for obj in objects:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = objects[0]
    bpy.ops.export_scene.gltf(filepath=str(OUT / (name+'.glb')), export_format='GLB',
                              use_selection=True, export_animations=False, export_cameras=False,
                              export_lights=False, export_yup=True)
    print(name, 'triangles', sum(len(p.vertices)-2 for o in objects for p in o.data.polygons))
    return objects


if __name__ == '__main__':
    for args in [('broadleaf', 47, 5.8, 2.7, 0.2), ('spire', 91, 7.2, 1.25, -0.15), ('windswept', 138, 4.7, 2.3, 1.3)]:
        build_tree(*args)
