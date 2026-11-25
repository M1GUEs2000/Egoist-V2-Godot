# UVs en espacio de mundo (box mapping) para piezas de nivel.
#
# Uso en Blender: pestaña Scripting > abrir este archivo > Run Script (Alt+P).
# - Object Mode: proyecta TODAS las caras de los objetos mesh seleccionados.
# - Edit Mode: proyecta solo las caras seleccionadas del objeto en edición.
#
# Cada cara se proyecta desde el eje dominante de su normal (en mundo), así la textura
# tiene el mismo tamaño en todo el nivel y continúa de un objeto al otro sin costuras.
# En paredes, V sigue a Z: la textura queda derecha (ladrillos horizontales).
#
# Ojo: los duplicados enlazados (Alt+D) comparten malla, y las UVs quedan calculadas
# para la posición del último que se procesa. Hacerlos únicos antes (Object > Relations >
# Make Single User > Object & Data). Si después movés o escalás el objeto, volver a correrlo.

import bmesh
import bpy

METROS_POR_REPETICION: float = 3.0  # Una repetición de la textura cada 3 m (igual que nivel 5).


def _uv_de(co, n) -> tuple:
    ax, ay, az = abs(n.x), abs(n.y), abs(n.z)
    if az >= ax and az >= ay:  # Piso / techo.
        u = co.x if n.z >= 0.0 else -co.x
        v = co.y
    elif ax >= ay:  # Pared mirando a ±X.
        u = co.y if n.x >= 0.0 else -co.y
        v = co.z
    else:  # Pared mirando a ±Y.
        u = -co.x if n.y >= 0.0 else co.x
        v = co.z
    return (u / METROS_POR_REPETICION, v / METROS_POR_REPETICION)


def _proyectar(bm: bmesh.types.BMesh, matriz, solo_seleccion: bool) -> int:
    capa = bm.loops.layers.uv.active or bm.loops.layers.uv.new("UVMap")
    rot = matriz.to_3x3().inverted().transposed()  # Normales a mundo, aun con escala no uniforme.
    caras = 0
    for cara in bm.faces:
        if solo_seleccion and not cara.select:
            continue
        n = (rot @ cara.normal).normalized()
        for loop in cara.loops:
            loop[capa].uv = _uv_de(matriz @ loop.vert.co, n)
        caras += 1
    return caras


def main() -> None:
    ctx = bpy.context
    if ctx.mode == "EDIT_MESH":
        obj = ctx.edit_object
        bm = bmesh.from_edit_mesh(obj.data)
        caras = _proyectar(bm, obj.matrix_world, True)
        bmesh.update_edit_mesh(obj.data)
        print(f"[uvs_en_mundo] {obj.name}: {caras} caras seleccionadas")
        return
    for obj in ctx.selected_objects:
        if obj.type != "MESH":
            continue
        bm = bmesh.new()
        bm.from_mesh(obj.data)
        caras = _proyectar(bm, obj.matrix_world, False)
        bm.to_mesh(obj.data)
        bm.free()
        obj.data.update()
        print(f"[uvs_en_mundo] {obj.name}: {caras} caras")


main()
