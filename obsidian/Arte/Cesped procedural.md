---
title: Cesped procedural
tags:
  - egoist
  - arte
  - sistema
status: prototype
system_status: E2
hito: H3
---

# Cesped procedural

`world/stylized/stylized_scene_3.tscn`, nodo `Campo/Cesped`, conserva los mechones de `grass_4.png`, sus UV, proporciones y billboard cilindrico,
con colocacion procedural en GPU. Es una variante del sandbox [[Stylized Scene]], separada del
cesped de Terrain3D y del viejo [[Cesped]]. El estilo/densidad requieren aprobacion jugando.

## Contrato

- `world/stylized_3/procedural_grass.gd` extiende `StylizedGrass`: conserva los paneles
  `Campo/Area` y `Campo/ControlsCombinado`, el clump map del piso y el reciclaje de sectores.
- `procedural_grass.gdshader` calcula raiz, altura y fase desde `INSTANCE_ID`,
  celda y semilla; no recibe un transform distinto por hoja. Volver a la misma celda da el mismo pasto.
- Solo tres `MultiMesh` para todo el campo, con buffers identidad subidos de una vez al reconstruir.
  Cada sector reutiliza uno segun la distancia a la camara. Con pixel art se consulta la camara
  activa del grupo `camera_output`, no una camara desactivada del viewport raiz.
- `procedural_grass_material.tres` conserva la paleta y el frente de cambio de mundo de
  `cesped_campo.tres`, pero es independiente: las otras escenas conservan sus materiales.
- `data/procedural_grass_tuning.gd` / `.tres` exponen presupuesto, curva, viento individual y anti-canto.

## Optimizaciones

| Distancia al sector | Instancias enviadas | Segmentos por hoja |
|---|---|---|
| Menos de 28 m | 100 % | 2 |
| 28-48 m | 50 % | 1 |
| Desde 48 m | 25 % | 1 |

El orden de IDs es estable: los LOD usan subconjuntos de las mismas hojas. Las hojas sobrantes
se achican en los 8 m anteriores al cambio, para evitar sustituir de golpe un conjunto por otro.
La transicion se evalua por mechon; el cambio de buffer espera a que todo el AABB del sector
cruce el umbral. `LIGHT_VERTEX` conserva la superficie visible por defecto; usar el origen del
sector causa cuadros y usar la raiz hundida en el piso causa autosombra falsa.
Las hojas restantes ensanchan gradualmente hasta 1.3x para compensar cobertura distante.
Los sectores quedan fuera del render por frustum/rango (70 m). El shader rechaza hojas fuera
de un frustum conservador antes de calcular viento/color, pero **no compacta un buffer mediante
compute ni elimina el costo de invocar sus vertices**. No es una copia del renderer de Sucker Punch.

La silueta conserva `grass_4.png`, alpha scissor (0.35), UV scale 1.74 y offset (0, -0.03).
No usa alpha blend ni fade transparente del motor.
El color por zona y barrido se calculan en vertex y viajan como varyings planos; el fragment
recorta la textura original, mezcla punta/base e ilumina. Las sombras proyectadas siguen apagadas por defecto.

El viento muestrea ruido desplazado sobre el mundo y lo concentra en rafagas (`gust_power`),
mas una oscilacion con fase distinta por hoja. La raiz queda fija; la curva cuadratica y la
punta se doblan con el viento y con el empuje del jugador.

El **anti-canto** conserva el billboard cilindrico original. Cuando viento o empuje dejan la
superficie rasante, recupera ancho segun la normal de la tarjeta y el angulo hacia la camara,
con umbral `edge_width` (0.45) y limite `max_width` (2.5). De frente mantiene el ancho original.
`width_ratio = 1` y `lean = 0` conservan las proporciones y orientacion de reposo del usuario.

## Mascara y limites

La CPU solo hornea densidad/altura/obstaculos sobre una grilla de 16x16 texeles por sector,
con prefiltro fisico por sector. El cilindro cubre el texel completo para no atravesar paredes finas.
El atlas es comun, sin mipmaps y con nearest; solo se actualiza al reconstruir o reciclar sectores.
La mascara de colisiones es estatica hasta que se recicla/reconstruye la celda; los objetos moviles
no abren claros permanentes. El suelo del campo es plano; esta variante no sigue alturas de Terrain3D.
Las flores siguen desactivadas en esta escena; el atlas de mechones no contiene tarjetas florales.

La escena usa 120 m de lado, densidad 8.3: 119.520 candidatos repartidos en 225 sectores
(531 por sector = 119.475 por redondeo), antes de claros, obstaculos, distancia y frustum.
Esto no es el numero de hojas visibles ni una medicion del tiempo GPU.

## Verificacion

`tools/check_procedural_grass.gd` comprueba buffers compartidos, instancias 1000/500/250,
vertices 6/4/4 por tarjeta, mascara fisica, reciclaje estable, camara de pixel art y tuning en vivo.
Se ejecuta con `--headless --path . --script res://tools/check_procedural_grass.gd`.
Con renderer Forward+ real y `-- --capture` tambien dibuja el campo completo y guarda una
captura en `%TEMP%/egoist-procedural-grass.png`. El test es una fixture de contrato, no gameplay.
La prueba del juego siempre usa la main scene declarada en `project.godot`.

Pendiente: aprobar densidad, silueta anti-canto, transiciones LOD y viento jugando la escena 3;
El MCP verifico el atlas y los LOD en ejecucion. Una comparacion local con escena congelada
y la misma camara registro 4.174 ms GPU con el campo anterior, 3.180 ms con el nuevo y 2.762 ms
sin cesped (tiempo del viewport completo, no solo del cesped; no es un benchmark universal).

Relacionado: [[Cesped]], [[Cesped de referencia]], [[Stylized Scene]], [[Viraje de Mundo]].

La variante para suelo con relieve vive en [[Cesped Terrain3D]].
