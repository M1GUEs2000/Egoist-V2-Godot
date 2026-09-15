"""Genera el cuadrante de prueba: la receta del cesped del TUTORIAL con NUESTRA silueta.

Correr con:  python build_quadrant.py        (desde esta carpeta)

QUE ES ESTE CUADRANTE
Un A/B controlado contra el bosque del tutorial que ya vive en la escena. Todo lo
que se puede copiar del tutorial se copia tal cual -- shader, viento, corte alpha,
LIGHT_VERTEX, color del suelo igual al del cesped, capa visual 2 y su omni calido.
Lo unico que cambia es la SILUETA, que sale de nuestro cesped_atlas.png.

Sirve para separar dos cosas que hasta ahora venian juntas: si con la receta del
tutorial nuestra hoja se ve bien, el problema era la receta; si se sigue viendo
rala, el problema es el arte.

POR QUE LA LUZ TIENE cull_mask = 3 Y NO 2
El bosque del tutorial vive aislado en la capa visual 2 y su omni tiene
cull_mask = 2; el Sun de la escena tiene cull_mask = 1 y alumbra al resto. Son
dos mundos de luz que no se tocan. Copiar eso tal cual tenia una consecuencia
que no se ve hasta que entras al cuadrante: el jugador esta en la capa 1, o sea
que para esta luz NO EXISTE -- no lo alumbra y, sobre todo, el jugador no
proyecta sombra sobre el cesped. El cuadrante parecia "sin sombras" no porque el
shader no las reciba, sino porque no habia nada que las tirara.
cull_mask = 3 (capas 1 y 2) hace que esta luz vea al jugador tambien. Como es
omni y no direccional, su alcance queda contenido en el cuadrante y no ensucia
la iluminacion de las islas.

Aparte de eso: sin arboles no hay otro proyector de sombra. La unica sombra que
se va a ver sobre el cesped es la del jugador.

TRES DECISIONES QUE NO SON OBVIAS

1. El corte del alpha lo decide ALPHA_CUT, hoy en 0.25 -- el mismo que usa
   nuestro stylized_grass.gdshader, no el 0.75 del tutorial. El porque, con las
   mediciones, esta en el comentario de esa constante.

   La mascara se hornea BINARIA, y eso no es cosmetico: el shader declara la
   textura como `source_color`, asi que le aplica decodificacion sRGB antes de
   compararla contra su ALPHA_SCISSOR_THRESHOLD, y sobre una rampa suave el
   corte efectivo se correria. Horneandola binaria, 0 y 1 son puntos fijos de
   sRGB y el scissor del tutorial devuelve exactamente la silueta que decidio
   ALPHA_CUT, sin desvio.

2. La carta reusa el quad del tutorial (`grass_plane_mesh`), que trae las
   normales (0, +1, 0) horneadas -- verificado decodificando sus bytes. Esa
   normal vertical es lo que hace que el cesped reciba la misma luz que el suelo;
   sin ella el truco no funciona. El quad es cuadrado (0.5 x 0.5) y nuestra celda
   de atlas es 128x192 (aspecto 0.667), asi que la proporcion se corrige con
   ESCALA NO UNIFORME en la instancia (ancho 1.0, alto 1.5). El shader la respeta
   porque su bloque "Billboard Keep Scale" lee `length()` de cada columna por
   separado. Asi no hay que hornear una malla nueva ni se estira la hoja.

3. La densidad NO es la del tutorial (7 inst/m2) sino la que iguala su COBERTURA
   de hoja por m2 de suelo. Su textura llena 36% de la carta; la nuestra llena
   14.5% al corte 0.25 (8.2% si se corta en 0.75). Copiar su densidad copiaria
   su numero, no su resultado: con la misma cobertura hacen falta 26.7 inst/m2
   en vez de sus 7, y ese factor ES el hallazgo. Ver TARGET_COVERAGE abajo.
"""

import random
from pathlib import Path

from PIL import Image

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
ATLAS = ROOT / "assets/models/cesped_referencia/billboard/cesped_atlas.png"

ATLAS_ROWS = 4
ROW = {"tall": 0, "medium": 1, "short": 2}
# Donde se corta el alpha del atlas. 191 = 0.75 (el ALPHA_SCISSOR_THRESHOLD del
# shader del tutorial); 64 = 0.25 (el que usa nuestro stylized_grass.gdshader).
#
# Este numero pesa mas de lo que parece, y NO es una cuestion de la malla. El
# alpha del atlas no es binario: el filo de cada hoja es una rampa antialias.
# Medido sobre la fila medium, la silueta se reparte asi:
#     74.7% vacio | 10.8% por debajo de 0.25 | 6.2% entre 0.25 y 0.75 | 8.2% nucleo
# O sea que el 43% de la hoja vive en ese borde suave. Cortar en 0.75 lo tira y
# deja 8.2%; cortar en 0.25 lo conserva y deja 14.5% -- casi el doble de hoja
# con exactamente el mismo modelo.
ALPHA_CUT = 64

# Mismo color para hoja y suelo (la regla del tutorial), y es el VERDE DEL
# TUTORIAL, no nuestro menta. No es capricho: las "matas oscuras" del tutorial
# salen de `ALBEDO = grass_color * noise`, con el ruido cuantizado a 5 escalones
# dentro de 0.71..1.0. Sobre un verde saturado ese 29% de rango se lee como
# manchones oscuros y claros bien distintos; sobre nuestro menta desaturado, y
# encima teñido por el omni calido, se aplasta a un oliva plano y los manchones
# desaparecen. El cuadrante es "el cesped del tutorial con NUESTRA silueta", asi
# que lo unico que sale de nuestro lado es la forma de la hoja.
GRASS_COLOR = (0.101960786, 0.6901961, 0.21176471)

FIELD = 24.0                 # lado del campo de cesped, en metros
GROUND = 26.0                # el suelo sobresale 1 m por lado para que no quede borde pelado
# Tamano de la mata. El aspecto 0.667 es obligatorio: es el de la celda del
# atlas (128x192), y cualquier otro estira la hoja. La ALTURA se subio a 1.5 m
# para que el cesped tape al jugador (mide ~1.8 m): con los 0.75 m de la primera
# version le llegaba a la rodilla y nunca iba a cubrirlo.
CARD_W, CARD_H = 1.0, 1.5
SIZE_JITTER = (0.85, 1.15)
SEED = 20250914

# Cobertura objetivo = la del tutorial (143% de hoja por m2 de suelo).
# hoja por instancia = CARD_W * CARD_H * relleno_de_la_fila
# El relleno de cada fila NO se hardcodea: lo mide bake_mask() sobre la mascara
# recien horneada y viaja hasta counts(). Asi cambiar ALPHA_CUT recalcula solo
# la densidad, sin que quede un numero viejo mintiendo en el archivo.
TARGET_COVERAGE = 1.43
TALL_SHARE = 0.10            # una de cada diez matas es de la fila alta, como acento


def bake_mask(row_name: str, out: Path) -> float:
    """Escribe la fila del atlas como mascara binaria en RGB (el shader lee .r)."""
    atlas = Image.open(ATLAS).convert("RGBA")
    w, h = atlas.size
    ch = h // ATLAS_ROWS
    cell = atlas.crop((0, ROW[row_name] * ch, w, (ROW[row_name] + 1) * ch))
    alpha = cell.getchannel("A").point(lambda v: 255 if v >= ALPHA_CUT else 0)
    Image.merge("RGB", (alpha, alpha, alpha)).save(out)
    hits = sum(1 for v in alpha.getdata() if v > 0)
    return hits / (w * ch)


def counts(fill: dict[str, float]) -> dict[str, int]:
    """Cuantas matas de cada fila hacen falta para igualar la cobertura del tutorial."""
    card = CARD_W * CARD_H
    leaf_needed = TARGET_COVERAGE * FIELD * FIELD
    # leaf_per = card * fill, promediado segun el reparto entre filas
    leaf_avg = card * ((1.0 - TALL_SHARE) * fill["medium"] + TALL_SHARE * fill["tall"])
    total = int(round(leaf_needed / leaf_avg))
    tall = int(round(total * TALL_SHARE))
    return {"medium": total - tall, "tall": tall}


def buffer_for(n: int, rng: random.Random) -> str:
    """Buffer plano del MultiMesh: 12 floats por instancia, filas de la matriz 3x4.

    Sin rotacion: el billboard del tutorial PISA la base del MODEL_MATRIX y solo
    conserva traslacion y longitudes de columna, asi que rotar la instancia no se
    veria. Solo viaja escala (con la correccion de aspecto) y posicion.
    """
    half = FIELD * 0.5
    out: list[str] = []
    for _ in range(n):
        s = rng.uniform(*SIZE_JITTER)
        sx = s * (CARD_W / 0.5)          # el quad base mide 0.5 de ancho
        sy = s * (CARD_H / 0.5)          # y 0.5 de alto
        x = rng.uniform(-half, half)
        z = rng.uniform(-half, half)
        for v in (sx, 0.0, 0.0, x,
                  0.0, sy, 0.0, 0.0,
                  0.0, 0.0, sx, z):
            out.append(f"{v:g}")
    return ", ".join(out)


def main() -> None:
    HERE.mkdir(parents=True, exist_ok=True)
    fills = {}
    for name in ("medium", "tall"):
        fills[name] = bake_mask(name, HERE / f"mask_{name}.png")
        print(f"mascara {name:6}: {fills[name]*100:.1f}% de la celda (corte {ALPHA_CUT/255:.2f})")

    n = counts(fills)
    total = sum(n.values())
    print(f"\ncampo {FIELD:.0f}x{FIELD:.0f} m = {FIELD*FIELD:.0f} m2")
    print(f"  medium {n['medium']}  +  tall {n['tall']}  =  {total} matas  ({total/(FIELD*FIELD):.1f} inst/m2)")
    leaf = sum(n[k] * CARD_W * CARD_H * fills[k] for k in n)
    print(f"  cobertura resultante: {100*leaf/(FIELD*FIELD):.0f}%  (objetivo {TARGET_COVERAGE*100:.0f}%)")

    rng = random.Random(SEED)
    buf_medium = buffer_for(n["medium"], rng)
    buf_tall = buffer_for(n["tall"], rng)

    r, g, b = GRASS_COLOR
    tscn = f"""[gd_scene load_steps=14 format=3]

[ext_resource type="ArrayMesh" path="res://world/stylized_2/mymesh/grass_card.tres" id="1_card"]
[ext_resource type="Shader" path="res://world/stylized_2/tutorial/Shaders/grass_billboard.gdshader" id="2_grass"]
[ext_resource type="Shader" path="res://world/stylized_2/tutorial/Shaders/ground_shader.gdshader" id="3_ground"]
[ext_resource type="Texture2D" path="res://world/stylized_2/tutorial/Assets/Textures/noise.tres" id="4_noise"]
[ext_resource type="Texture2D" path="res://world/stylized_2/mymesh/mask_medium.png" id="5_medium"]
[ext_resource type="Texture2D" path="res://world/stylized_2/mymesh/mask_tall.png" id="6_tall"]

[sub_resource type="PlaneMesh" id="PlaneMesh_ground"]
size = Vector2({GROUND}, {GROUND})

[sub_resource type="ShaderMaterial" id="Mat_ground"]
shader = ExtResource("3_ground")
shader_parameter/ground_color = Color({r}, {g}, {b}, 1)
shader_parameter/outline_mask = 1.0

[sub_resource type="ShaderMaterial" id="Mat_medium"]
shader = ExtResource("2_grass")
shader_parameter/grass_color = Color({r}, {g}, {b}, 1)
shader_parameter/grass_alpha = ExtResource("5_medium")
shader_parameter/grass_bend_amount = 1.0
shader_parameter/sway_back = 1.0
shader_parameter/light_steps = 3.0
shader_parameter/wind_noise = ExtResource("4_noise")
shader_parameter/wind_scale = 0.025
shader_parameter/wind_speed = 0.075
shader_parameter/wind_strength = 0.4
shader_parameter/wind_direction = Vector3(0, 0, 1)

[sub_resource type="ShaderMaterial" id="Mat_tall"]
shader = ExtResource("2_grass")
shader_parameter/grass_color = Color({r}, {g}, {b}, 1)
shader_parameter/grass_alpha = ExtResource("6_tall")
shader_parameter/grass_bend_amount = 1.0
shader_parameter/sway_back = 0.5
shader_parameter/light_steps = 3.0
shader_parameter/wind_noise = ExtResource("4_noise")
shader_parameter/wind_scale = 0.025
shader_parameter/wind_speed = 0.075
shader_parameter/wind_strength = 0.4
shader_parameter/wind_direction = Vector3(0, 0, 1)

[sub_resource type="BoxShape3D" id="Box_ground"]
size = Vector3({GROUND}, 1, {GROUND})

[sub_resource type="MultiMesh" id="MM_medium"]
transform_format = 1
instance_count = {n['medium']}
mesh = ExtResource("1_card")
buffer = PackedFloat32Array({buf_medium})

[sub_resource type="MultiMesh" id="MM_tall"]
transform_format = 1
instance_count = {n['tall']}
mesh = ExtResource("1_card")
buffer = PackedFloat32Array({buf_tall})

[node name="MyMeshQuadrant" type="Node3D"]

[node name="Ground" type="MeshInstance3D" parent="."]
layers = 2
mesh = SubResource("PlaneMesh_ground")
surface_material_override/0 = SubResource("Mat_ground")

[node name="GroundBody" type="StaticBody3D" parent="Ground"]

[node name="CollisionShape3D" type="CollisionShape3D" parent="Ground/GroundBody"]
transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 0, -0.5, 0)
shape = SubResource("Box_ground")

[node name="GrassMedium" type="MultiMeshInstance3D" parent="."]
layers = 2
cast_shadow = 0
material_override = SubResource("Mat_medium")
multimesh = SubResource("MM_medium")

[node name="GrassTall" type="MultiMeshInstance3D" parent="."]
layers = 2
cast_shadow = 0
material_override = SubResource("Mat_tall")
multimesh = SubResource("MM_tall")

[node name="WarmLight" type="OmniLight3D" parent="."]
transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 10, 0)
light_color = Color(1, 0.685, 0.37, 1)
light_energy = 1.2
light_cull_mask = 3
shadow_enabled = true
omni_range = 45.0
"""
    out = HERE / "mymesh_quadrant.tscn"
    out.write_text(tscn, encoding="utf-8")
    print(f"\nescrito: {out}  ({out.stat().st_size/1024/1024:.1f} MB)")


if __name__ == "__main__":
    main()
