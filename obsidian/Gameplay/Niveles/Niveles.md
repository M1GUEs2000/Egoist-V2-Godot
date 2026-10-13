---
title: Niveles
tags:
  - egoist
  - gameplay
  - niveles
  - blender
status: active
---

# Niveles

> [!important] Este es EL metodo para hacer niveles
> Casi todos los niveles se arman asi: **en Blender**, con Empties etiquetados para las piezas del
> juego. Godot importa el `.blend` directo y un script lo convierte en el nivel jugable. Antes de
> armar, modificar o revisar un nivel, se lee esta nota entera.

Blender es la **fuente** del nivel. Lo que se toque a mano en Godot sobre el resultado del import se
pierde en el proximo reimport: posicion, tipo, mundo y medidas de cada pieza se cambian en Blender.
El *feel* de cada pieza (velocidades, camara, tiempos) sigue viviendo en su escena de Godot, con sus
defaults; Blender solo pisa lo que declara.

## Como funciona

```
nivel.blend  --(Godot importa con Blender 5.1)-->  glTF con extras  --(level_import.gd)-->  nivel armado
                                                                                          |
escena jugable (.tscn) = ambientacion + Player + instancia del .blend  <------------------'
```

- `world/levels/level_import.gd`: el `EditorScenePostImport` comun a todos los niveles.
- Cada objeto de Blender lleva **Custom Properties** (Object Properties > Custom Properties). Llegan a
  Godot como el metadata `extras` y el script las lee.
- **Guardar en Blender (Ctrl+S) y hacer clic en la ventana de Godot reimporta el nivel solo.** No hay
  export manual.

## Receta para un nivel nuevo

1. **Carpeta**: `world/levels/<nivel>/`. El `.blend` va ahi adentro, nunca en `Documents/Blender`
   (una copia fuera del repo no llega a Godot).
2. **El `.import` del `.blend`**: copiar el de `world/levels/playa_escombros/` (cambiando solo lo que
   haga falta). Lo importante: `import_script/path="res://world/levels/level_import.gd"`, sin
   camaras ni luces. Escribirlo **antes** del primer scan; si Godot ya lo importo, cambiar el script
   desde el dock Import y reimportar.
3. **Armar en Blender**: geometria como mallas comunes, piezas como Empties con `egoist_tipo` (tabla
   de abajo), y `egoist_mundo` en lo que pertenezca a un mundo.
4. **Escena jugable**: `world/levels/<nivel>/<nivel>.tscn`, copiando la de la playa: ambientacion de
   la escena 3 (cielo, niebla, sol, CameraRig, pixel art, sombras de nubes, WorldVisual,
   luciernagas), el Player y un nodo `Nivel` que instancia el `.blend`.
5. **Probar**: el juego se corre entero (la main scene de `project.godot`). Para jugar el nivel nuevo
   hay que apuntar la main scene a el.

## Que se pone en Blender

### Etiquetas

| Custom Property | Que dice | Valores |
|---|---|---|
| `egoist_tipo` | Que es | Empties: `punto`, `tubo`, `riel`, `plataforma`, `mano_hold`, `destino` · Mallas: `muro_impulso` |
| `egoist_mundo` | En que mundo existe (cualquier objeto: malla o Empty) | `vivo`, `muerto`, `ambos`, `alterna` |

Sin `egoist_tipo`, una malla es **geometria**: se queda como esta y recibe colision estatica con su
forma exacta (`colision = false` la deja sin). Sin `egoist_mundo`, la cosa es solida en los dos
mundos. Con mundo recibe un [[Afiliacion de Mundo|WorldMembership]]: fuera de su mundo se ve como
cascara y no choca; `alterna` es el modo TIMED (cambia sola cada tantos segundos).

Una malla con `egoist_tipo = muro_impulso` es geometria igual (colision siempre, `colision` se
ignora) y ademas es una pared de [[Wall Slide y Wall Jump#Wall Impulse|Wall Impulse]]: su cuerpo
recibe una `WallImpulseSurface` con `data/wall_impulse_default.tres`. Con la Custom Property
`tuning` (ruta `res://` a otro `WallImpulseTuning`) usa ese. La senal verde permanente sale de las
caras pintadas con el material `WallImpulseEmit` (y la malla necesita otro material mas, que es el
que se ve en esas caras); sin caras pintadas el muro funciona igual, solo brilla al usarlo.

### Piezas

Las medidas salen de la **escala del Empty, en metros**. Se rota el Empty para orientar la pieza.

| `egoist_tipo` | Pieza en Godot | Empty en Blender | Medida / props |
|---|---|---|---|
| `punto` | ArmGrabPoint | Esfera | — |
| `tubo` | ArmSpinBar | Cubo, tamaño 0.5 | Largo = escala X |
| `riel` | ArmRailGrab | Circulo, tamaño 1 | Radio = escala X · `giro` 90 o 180 · `espejo` |
| `plataforma` | Platform | Cubo, tamaño 0.5 | Tamaño = escala (3 ejes) · `mover`, `girar`, `caer`, `tiempo_viaje`, `tiempo_giro` |
| `mano_hold` | Marcador (sin mecanica aun) | Cono | Hijo `destino` · `velocidad` |
| `destino` | — (lo lee su padre) | Flecha, **hijo** de la pieza | A donde va la pieza |

- **Esquinas = `riel` de 90.** El prisma (ArmCurvePrism) ya no se usa en niveles.
- **Riel**: es horizontal a la altura del Empty y su centro es el origen. Se entra por el lado −X
  y dobla hacia +X; si dobla para el otro lado, `espejo = True`.
- **Recorridos** (plataforma que viaja, mano hold): un Empty **hijo** con `egoist_tipo = destino`. El
  glTF no exporta curvas, asi que el camino es un punto. La plataforma saca de ahi su `direction` y
  su `distance`.
- **Cualquier export de la pieza** se puede poner como Custom Property con su nombre exacto
  (`trip_duration`, `spin_speed_max`, `fall_delay`...) y se aplica tal cual. Si el nombre no existe,
  el import avisa con un warning.
- La [[Helping Hand]] **pull** (zona verde) todavia no tiene tipo: se coloca en Godot.

### Convenciones

- Nombre del objeto = tipo + numero + mundo: `tubo_03_muerto`, `plataforma_mueve_02`. El nombre pasa
  tal cual al nodo de Godot.
- Colecciones por clase (`Suelo`, `Escombros`, `Interactuables`, `Manos`, `Plataformas`): solo
  ordenan Blender, Godot no las ve.
- Greybox hasta H3: colores planos por mundo (gris neutro, verde vivo, violeta muerto, celeste ambos,
  naranja alterna) para leer el nivel en Blender.
- `show_name` prendido en los Empties para leer el nivel desde el viewport.
- **Referencias que no van al juego** (el personaje para escala, mallas que miden saltos): en un
  nivel con `blender/nodes/visible=2` (Renderable) en su `.import`, se les apaga el render en
  Blender (icono de camara en el Outliner) y Godot no las importa. Sin eso, toda malla es geometria
  con colision.

## Cuidados

> [!warning] Reimportar con la escena abierta puede crashear el editor
> Antes de volver de Blender, **guardar la escena en Godot** y, mejor, tener abierta otra escena.

- La geometria que se tiene que agarrar (filos) sigue la regla de [[Blender Pipeline#Geometria que el juego tiene que agarrar]]:
  caras laterales de 1 m o mas y tope plano.
- Los `.blend1` (backups de Blender) no se commitean.
- El Mar de la playa tiene colision (se camina sobre el agua) hasta que haya zona de respawn.
- **Tipo nuevo**: se agrega a `PIECES` en `level_import.gd` (y su caso en `_configure` si sus medidas
  salen de la escala), y se documenta en la tabla de esta nota.

## Niveles

| Nivel | Carpeta | Que es |
|---|---|---|
| Playa con escombros | `world/levels/playa_escombros/` | Greybox de prueba con todas las piezas y los cuatro mundos. |
| Prueba nivel 5 | `world/levels/prueba_nivel_5/` | Greybox con el catalogo de piezas (coleccion `Traversal`, un ejemplar de cada una sobre el piso del origen) para duplicar al armar, y dos muros curvos de impulso (`muro_impulso_01/02`). Importa solo lo renderizable. |

## Relacionado

- [[Blender Pipeline]]
- [[Brazo]]
- [[Helping Hand]]
- [[Plataformas]]
- [[Afiliacion de Mundo]]
- [[Areas]]
