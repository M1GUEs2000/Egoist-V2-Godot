---
title: Direccion de Arte — 3D Pixel Art
tags:
  - egoist
  - arte
  - decision
status: planned
hito: H3
---

# Direccion de Arte — 3D Pixel Art

> [!important] Decision comprometida
> El estilo visual objetivo de Egoist **siempre fue** el 3D pixel art estilo
> **t3ssel8r**: escena 3D real renderizada a baja resolucion con luz escalonada
> y contornos, que se lee como pixel art prerenderizado pero se mueve como 3D.
> No es una idea potencial — es la meta de H3. Hasta H3 sigue la regla madre:
> cero arte final, greybox y claridad mecanica.

## El stack tecnico (referencia: video breakdown del estilo t3ssel8r)

| Pieza | Como se logra | Nota para Godot 4.7 |
|---|---|---|
| Pixeles gordos | `SubViewport` a **640x360** escalado a pantalla completa | Config de escena, sin shaders |
| Sin deformacion de pixeles | Camara **ortogonal** (near y far del mismo tamano: nada cambia de tamano con la distancia) + pitch -30° | Nuestro `CameraRig` ya usa pitch 30 — el encuadre calza |
| Luz escalonada | Toon shader: clampear la iluminacion a 3-4 umbrales fijos | Shader de luz custom |
| Contornos | Post-proceso en dos partes: **depth** vs vecinos = silueta; **dot product de normales** vs vecinos = aristas internas. La atenuacion de luz aclara/oscurece el borde | Shader de pantalla sobre el SubViewport |
| Modelos estilizados | Blender: cubo → subsurf → remesh → displacement con noise → decimate planar → triangulate. Cellular noise = ladrillos | Encaja en el workflow de [[Blender Pipeline]] |
| Pasto/follaje | MultiMesh de quads billboard; cada hoja sombreada con la luz del **origen del modelo** (un solo tono por instancia) | En Godot 4 sale con `varying` vertex→fragment, **sin recompilar el engine** |

## Impacto en sistemas existentes (para cuando llegue H3)

- **[[Camara]] / [[Lock On]]**: el zoom del lock-on (`lock_zoom_*`) funciona por
  **distancia** — en proyeccion ortogonal la distancia no cambia nada. Habra que
  reimplementarlo sobre el `size` de la proyeccion. Pasar a ortogonal regresa
  Camara y Lock-on un estado (E3→E2) hasta re-probarse jugando.
- **[[Colores de mundo]] / [[Bloques]]**: la legibilidad actual vive en emision,
  OmniLights y particulas aditivas. A 640x360 con luz escalonada, el glow y el
  bloom se comportan distinto — revalidar que bloques, mundos y telegraphs se
  sigan leyendo.
- **Rendimiento**: renderizar a 640x360 es mas barato que resolucion nativa —
  el estilo juega a favor, no en contra.

## Que NO hacer antes de H3

- No cambiar la camara a ortogonal ahora: la cámara esta aprobada jugando (E3)
  en perspectiva y el feel de H1 se valida sobre eso.
- No escribir los shaders todavia: sin el greybox final, tunear umbrales de toon
  y contornos es trabajo tirado.
- Si se disenan features nuevas de camara, tener presente que el destino es
  ortogonal: evitar mecanicas que dependan de la perspectiva.

## Experimento visual en H1 (2026-08-03)

Por decision de Tutupa, hay un primer pase reversible del look para evaluarlo antes de H3. Esta activo
en `test_scene` y en `world/lvl_1_v_0_1.tscn`.

### Stack que esta aplicado

- `visual/pixel_art/pixel_art_viewport.gd` crea un `SubViewport` que comparte el `World3D` y espeja
  la `Camera3D` real del `CameraRig`. La camara de gameplay sigue siendo la autoridad: no cambia
  proyeccion, control, FOV, zoom ni lock-on.
- El viewport se presenta con `TextureRect` a pantalla completa y filtro nearest, a `pixel_scale = 2`.
  El HUD queda fuera, nitido y recibe input normalmente.
- `visual/pixel_art/shaders/pixel_outline_post.gdshader` corre en un quad fullscreen dentro del
  SubViewport. Detecta siluetas por depth y aristas por normales; mide solo derecha/abajo para que
  el contorno ocupe un pixel interno, y oscurece el color local en vez de pintarlo negro plano.
  Se apaga con la distancia siguiendo la niebla de profundidad: `pixel_outline_post.gd` copia cada
  frame inicio, fin y curva del Environment y el contorno llega a 0 en `fog_depth_end + fog_margin`
  (10 m por default). Sin niebla de profundidad, contorno a toda distancia.
- En `test_scene`, los materiales greybox tambien usan `pixel_toon.gdshader`: la direccional se lee
  en bandas y las luces locales conservan radio suave con dithering fino. En `lvl_1_v_0_1` no se
  reemplazaron los materiales importados de rocas, paredes y texturas: el look de pantalla se aplica
  sin perder sus assets.
- El Environment de ambos pases limita glow a los niveles 1 y 2. Los niveles altos produjeron los
  cuadros enormes de luz; no reintroducirlos para intentar intensificar el bloom.

### Color de contorno por modelo

Propuesta de Claude, en prueba (E2), pedida por Tutupa porque con texturas la linea clara
(`outline_darkening` > 1) se pierde en el ruido de la textura.

- El material del contorno (`Mat_pixel_outline`) tiene `outline_palette`: **32 colores** (0..31). El
  **alfa** de cada uno dice cuanto manda sobre la linea de siempre: alfa 0 = color local *
  `outline_darkening` (lo de antes), alfa 1 = color fijo, que se lee igual sobre cualquier textura.
  Paleta vacia = todo como antes.
- Cada modelo elige su indice con el instance uniform `outline_color`
  (`visual/pixel_art/shaders/outline_color.gdshaderinc`): inspector del MeshInstance3D > *Instance
  Shader Parameters*, sin duplicar materiales. En niveles de Blender, Custom Property `contorno`.
  El 0 es el de todo lo que no se toco.
- Como viaja: el modelo escribe el indice en su `ROUGHNESS` (invertido: roughness 1 = indice 0) y el
  postproceso lo lee del buffer `normal_roughness`. La linea toma el color del modelo **de adelante**.
- Solo lo escriben `world_burn` y `pixel_toon`. Un StandardMaterial3D cae en el indice que diga su
  roughness (1.0 → 0, 0.3 → 22); Terrain3D y los shaders de `stylized_2/3` tambien, por su roughness
  o su `outline_mask`. El Player y la Espada hoy son StandardMaterial3D: para elegirles color hay que
  pasarlos a `pixel_toon` o fijar su roughness.

> [!warning] Godot 4.7 guarda la roughness tal cual
> La doc vieja de `hint_normal_roughness_texture` decodifica con `* 255/127` y un pliegue en 0.5 para
> objetos dinamicos. En 4.7 eso da indices espejados (el 1 se lee 29): se lee el canal directo.
> Medido en juego el 2026-11-23.

> [!warning] Transparencias y VFX
> El quad de outline tiene prioridad de render baja para calcular el borde antes de las transparencias.
> Particulas y trails deben conservar sus materiales/transparencia propios; no convertirlos a toon ni
> mover el quad al final sin volver a probarlos en juego.

### Limites y siguiente paso

Hay un prototipo de pasto H1/greybox (`visual/grass.gdshader`, ver [[Cesped]]) que reutiliza este
mismo modelo de luz — no es arte final ni la tecnica objetivo de esta tabla (un tono por instancia
sombreado desde el origen del modelo): por ahora comparte bandas/dithering con el resto del greybox
para no traer un segundo modelo de luz al mismo frame. Revisar ese punto cuando se retome pasto en
H3. El rim light contextual del jugador queda como pendiente H3: requiere integrar de forma fiable el
outline de postproceso con las luces y los materiales del personaje final. Ver [[backlog]].

## Sandbox de evaluacion (2026-09-08)

Existe una escena aislada, [[Stylized Scene]], para mirar este look completo antes de H3 con todo
tuneable en vivo desde un solo panel: toon, rim, halftone, pixelado, luces, cesped, cielo AllSky y
arboles del retro_nature_pack. No toca el juego — escribe solo sobre materiales propios de
`world/stylized/`. Es la herramienta para decidir la tabla de arriba mirandola, en vez de discutirla.

## Relacionado

- [[Stylized Scene]]
- [[Blender Pipeline]]
- [[Camara]]
- [[Colores de mundo]]
- [[Viraje de Mundo]]
- [[Paleta Mundo Vivo]]
- [[Paleta Mundo Muerto]]
- [[Cesped]]
- [[hitos]]
