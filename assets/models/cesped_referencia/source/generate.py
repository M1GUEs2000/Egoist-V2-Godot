"""Run with Blender --background --python generate.py. Units: metres."""
import bpy
import math
import random
from pathlib import Path
from mathutils import Vector

OUT = Path(__file__).resolve().parents[1]
bpy.ops.object.select_all(action='SELECT')
bpy.ops.object.delete(use_global=False)
mat = bpy.data.materials.new('Grass_VertexColors')
mat.use_nodes = True
mat.diffuse_color = (0.29, 0.43, 0.075, 1)
mat.use_backface_culling = False
nodes = mat.node_tree.nodes
color = nodes.new('ShaderNodeVertexColor')
color.layer_name = 'Color'
bsdf = nodes.get('Principled BSDF')
bsdf.inputs['Roughness'].default_value = 0.88
mat.node_tree.links.new(color.outputs['Color'], bsdf.inputs['Base Color'])

models = []
for variant, count, height in [('short', 15, .24), ('medium', 19, .38), ('tall', 13, .53)]:
    rng = random.Random(42 + count)
    verts, faces, colors, uvs = [], [], [], []
    for blade in range(count):
        angle = rng.uniform(0, math.tau)
        radius = math.sqrt(rng.random()) * .115
        root = Vector((math.cos(angle)*radius, math.sin(angle)*radius, 0))
        direction = Vector((math.cos(angle), math.sin(angle), 0))
        side = Vector((-math.sin(angle), math.cos(angle), 0))
        h = height * rng.uniform(.58, 1.15)
        width = rng.uniform(.009, .018)
        bend = rng.uniform(.025, .10)
        base = len(verts)
        tone = rng.uniform(.82, 1.16)
        for t, taper in [(0, .65), (.43, 1), (.78, .55)]:
            center = root + direction * bend*t*t + Vector((0,0,h*t))
            for s in [-1,1]:
                verts.append(tuple(center + side * width*.5*taper*s))
                colors.append(tuple(v*tone for v in (.055+.43*t, .095+.51*t, .012+.11*t))+(1,))
                uvs.append(((s+1)/2, t))
        verts.append(tuple(root+direction*bend+Vector((0,0,h))))
        colors.append((.66*tone,.70*tone,.22*tone,1))
        uvs.append((.5,1))
        faces.extend([(base,base+1,base+2),(base+1,base+3,base+2),
                      (base+2,base+3,base+4),(base+3,base+5,base+4),
                      (base+4,base+5,base+6)])
    mesh = bpy.data.meshes.new('SM_Grass_'+variant)
    mesh.from_pydata(verts, [], faces)
    mesh.update()
    obj = bpy.data.objects.new(mesh.name,mesh)
    bpy.context.collection.objects.link(obj)
    mesh.materials.append(mat)
    attr = mesh.color_attributes.new(name='Color',type='FLOAT_COLOR',domain='POINT')
    for i,c in enumerate(colors): attr.data[i].color = c
    uv = mesh.uv_layers.new(name='UVMap')
    for loop in mesh.loops: uv.data[loop.index].uv = uvs[loop.vertex_index]
    bpy.ops.object.select_all(action='DESELECT')
    obj.select_set(True)
    bpy.context.view_layer.objects.active=obj
    bpy.ops.export_scene.gltf(filepath=str(OUT/f'grass_{variant}.glb'),export_format='GLB',use_selection=True,export_materials='EXPORT',export_animations=False)
    models.append(obj)

# Editable source contains the three original meshes, presented side by side.
for i,obj in enumerate(models): obj.location.x = (i-1)*.55
bpy.ops.wm.save_as_mainfile(filepath=str(OUT/'source/grass_mechones.blend'))

# Separate presentation scene: the source file above stays clean.
for obj in models: obj.hide_render=True
rng=random.Random(501)
for i in range(1150):
    x,y=rng.uniform(-1.65,1.65),rng.uniform(-1.1,1.1)
    if (x/1.65)**2+(y/1.1)**2>1: continue
    source=rng.choices(models,[.42,.46,.12])[0]
    obj=bpy.data.objects.new('PreviewTuft',source.data)
    bpy.context.collection.objects.link(obj)
    obj.location=(x,y,0)
    obj.rotation_euler.z=rng.uniform(0,math.tau)
    s=rng.uniform(.65,1.15)
    obj.scale=(s,s,s*rng.uniform(.8,1.15))
bpy.ops.mesh.primitive_cylinder_add(vertices=96,radius=1,depth=.10,location=(0,0,-.065))
ground=bpy.context.object
ground.scale=(1.73,1.18,1)
earth=bpy.data.materials.new('Earth')
earth.diffuse_color=(.055,.072,.027,1)
ground.data.materials.append(earth)
world=bpy.context.scene.world
world.color=(.12,.12,.12)
def area(name,loc,power,size,color):
    data=bpy.data.lights.new(name,'AREA');data.energy=power;data.shape='DISK';data.size=size;data.color=color
    ob=bpy.data.objects.new(name,data);bpy.context.collection.objects.link(ob);ob.location=loc
    ob.rotation_euler=(-ob.location).to_track_quat('-Z','Y').to_euler()
area('Warm sunlight',(0,1.5,3),950,3,(1,.90,.66))
area('Soft fill',(-3,-2,2),500,4,(.73,.84,1))
bpy.ops.object.camera_add(location=(3,-4,2.7))
cam=bpy.context.object
cam.rotation_euler=(Vector((0,0,.1))-cam.location).to_track_quat('-Z','Y').to_euler()
cam.data.type='ORTHO';cam.data.ortho_scale=4.4
scene=bpy.context.scene;scene.camera=cam
scene.render.engine='CYCLES';scene.cycles.samples=32
scene.render.resolution_x=1100;scene.render.resolution_y=800;scene.render.resolution_percentage=100
scene.render.image_settings.file_format='PNG'
scene.render.filepath=str(OUT/'preview.png')
bpy.ops.render.render(write_still=True)
print('GRASS_COMPLETE: short=75, medium=95, tall=65 triangles')
