"""
Convierte en batch todos los .fbx de una carpeta a .glb usando Blender headless.

Uso:
    blender --background --python fbx_to_glb_batch.py -- <carpeta_origen> <carpeta_destino>
"""

import bpy
import os
import sys

argv = sys.argv
argv = argv[argv.index("--") + 1:] if "--" in argv else []

if len(argv) < 2:
    print("ERROR: faltan argumentos. Uso: -- <carpeta_origen> <carpeta_destino>")
    sys.exit(1)

input_dir = argv[0]
output_dir = argv[1]

os.makedirs(output_dir, exist_ok=True)

fbx_files = [f for f in os.listdir(input_dir) if f.lower().endswith(".fbx")]
print(f"Encontrados {len(fbx_files)} archivos .fbx en {input_dir}")

errores = []

for i, fbx_name in enumerate(fbx_files, 1):
    input_path = os.path.join(input_dir, fbx_name)
    output_name = os.path.splitext(fbx_name)[0] + ".glb"
    output_path = os.path.join(output_dir, output_name)

    print(f"[{i}/{len(fbx_files)}] {fbx_name} -> {output_name}")

    try:
        # Escena limpia por cada archivo para no arrastrar objetos del anterior
        bpy.ops.wm.read_factory_settings(use_empty=True)

        bpy.ops.import_scene.fbx(filepath=input_path)

        bpy.ops.export_scene.gltf(
            filepath=output_path,
            export_format="GLB",
            use_selection=False,
            export_apply=True,
        )
    except Exception as e:
        print(f"  ERROR procesando {fbx_name}: {e}")
        errores.append(fbx_name)

print("Conversion completa.")
if errores:
    print(f"Fallaron {len(errores)} archivos: {errores}")
