---
title: Helping Hand
tags:
  - egoist
  - gameplay
  - sistema
  - traversal
  - brazo
aliases:
  - helping_hand
  - helping_hands
  - Helping Hands
  - Mano Amiga
status: active
system_status: E3
hito: H1
---

# Helping Hand (Mano Amiga)

Las **Helping Hands** ("Manos Amigas") son una familia de apéndices, hilos y zarcillos reactivos del entorno diseñados para asistir al jugador en el traversal, navegación acrobática y recuperación de movimiento mediante el [[Brazo]].

A diferencia de los anclajes pasivos estáticos ([[brazo-interactuables|ArmGrabPoint]] o anillas fijas), una **Helping Hand** es una entidad dinámica del mundo con **percepción ambiental**, **autonomía motora** y **estados de reacción activa**: existe permanentemente en reposo, detecta al jugador a larga distancia, se estira proactivamente a su encuentro y ejecuta una asistencia mecánica al ser enlazada.

---

## Ciclo de Comportamiento

Toda Helping Hand comparte un ciclo de interacción en 6 etapas:

```mermaid
stateDiagram-v2
    [*] --> Idle: Siempre activo en el mundo
    Idle --> Busqueda: Jugador entra en Frustum 3D (~30m)
    Busqueda --> Idle: Jugador sale del Frustum (0.35s)
    Busqueda --> Enganche: Presionar L1 (Brazo conecta con la punta)
    Enganche --> AccionMecanica: Arrastre / Asistencia asistida
    AccionMecanica --> Lanzamiento: Ejecución y Snap de Cámara
    Lanzamiento --> Idle: Retorno al reposo orgánico
```

1. **Reposo Orgánico Aleatorio (Idle Wandering):**
   - El apéndice no aparece mágicamente cuando el jugador se acerca; vive siempre presente en el escenario.
   - Mientras no hay interacción, ejecuta oscilaciones armónicas y serpenteos espaciales procedurales (`idle_wander_speed`, `idle_wander_amplitude`, `idle_tether_length`).
   - Respeta colisiones contra paredes (`tether_blocked_by_walls`) recortando su alcance para no atravesar geometría sólida.

2. **Percepción de Largo Alcance (Frustum 3D):**
   - El emisor proyecta conos o pirámides truncadas de detección volumétrica (`Area3D` con `ConvexPolygonShape3D`) de hasta **30 metros** (`search_distance`).
   - La detección puede ser frontal o bidireccional sobre los ejes del emisor.

3. **Transición a Búsqueda Reactiva (0.2 s):**
   - En el instante en que el cuerpo del jugador ingresa al volumen de detección, la Helping Hand abandona suavemente su movimiento errático en exactamente **0.2 segundos** (`seek_transition_time = 0.2s`).
   - Su punta interactuable (`ArmInteractable`) se orienta y proyecta directamente hacia el jugador para ofrecerse como punto de anclaje.
   - Si el jugador abandona el área sin engancharse, la Helping Hand regresa con suavidad al reposo en 0.35 segundos (`return_transition_time`).

4. **Conexión con el Brazo (Input L1):**
   - La punta presenta un mesh esférico con brillo de emisión (`World.COLOR_TRAVERSAL_DASH_EMISSION`) y volumen de lock-on para el Brazo.
   - Al pulsar **L1**, el jugador dispara su hilo hacia la punta de la Helping Hand.

5. **Acción Mecánica:**
   - Toma autoridad del jugador mediante `PlayerArmGrab`, suspendiendo gravedad y fricción.
   - Aplica la asistencia física programada (por ejemplo, viaje en línea recta a 35 m/s hacia el núcleo del emisor).

6. **Lanzamiento y Orientación de Cámara (`snap_behind`):**
   - Al completar el recorrido, libera al jugador, detona la propulsión y estabiliza de inmediato la vista de la cámara situándola justo detrás de la trayectoria de salida (`CameraRig.snap_behind`), idéntico al estándar de los [[Bloques|bloques de traversal]].

---

## Catálogo de Tipos de Helping Hand

El sistema está diseñado para albergar diferentes variantes según su función de nivel:

| Tipo | Emisor / Pieza | Función | Estado |
|---|---|---|---|
| **1. Helping Hand de Impulso / Núcleo** *(Actual)* | `GreenJumpZone` (`world/green_jump_zone.tscn`) | Brota en ambas caras (+Z y -Z). Busca al jugador a 30 m, lo jala al centro a 35 m/s y lo dispara con un **wall jump al 120%** con snap de cámara. | **Implementado (E2)** |
| **Hold (Mano que lleva)** | `HelpingHandHold` (`world/helping_hand_hold.tscn`) | Se **parece** al pull (te busca con un zarcillo y te enganchas de la punta con L1) pero es **independiente**: búsqueda, zarcillo y tuning propios. Debajo de la mano cuelgan dos áreas que se editan por separado, el **inicio** (−X) y el **final** (+X). Al engancharla **no te jala**: es un organismo que **siempre te lleva de donde te agarraste hasta donde termina la hitbox del final**, por debajo de la mano y a tu distancia; solo cambia la rapidez. Al final te suelta por la tangente. Opcional (`travel_enabled`): la mano además viaja a su `destino`. **No toma el cuerpo**: un wall slide sigue siendo wall slide. | E1 (falta feel) |
| **2. Helping Hand de Columpio / Péndulo** *(Previsto)* | Anclajes colgantes de techo | Se descuelga ante el jugador en saltos sobre abismos ciegos, permitiendo engancharse para ganar arco de péndulo como una liana viva. | Concepto H1 |
| **3. Helping Hand de Rescate / Salvamento** *(Previsto)* | Fosas de muerte / zonas de vacío | Brota desde salientes inferiores al detectar que el jugador agota sus recursos aéreos, ofreciendo un último agarre de emergencia. | Concepto H2 |
| **4. Helping Hand Catapulta / Reorientación** *(Previsto)* | Nodos de esquina o curvas | Atrapa la trayectoria del jugador en el aire y lo redirecciona bruscamente en 90° sin necesidad de tocar paredes. | Concepto H2 |

---

## Implementación Técnica (Tipo 1: Green Jump Zone)

### Módulos y Nodos

```text
world/
  green_jump_zone.gd           <- Emisor central, áreas convexas front/back, lógica de transición y lanzamiento
  green_jump_zone_tether_tip.gd<- ArmInteractable en el extremo (GreenJumpZoneTetherTip) que recibe el L1
visual/
  vfx_tether.gd                <- Ribbon/tira procedural (ImmediateMesh + shader vfx_tether.gdshader)
data/
  green_jump_zone_tuning.gd    <- Resource con los knobs de alcance, idle, transición y cámara
  green_jump_zone_default.tres <- Instancia de configuración activa
```

### Contrato de Cámara

Al finalizar la asistencia, la Helping Hand invoca:
```gdscript
var camera_rig := get_tree().get_first_node_in_group("camera_rig") as CameraRig
if camera_rig != null and direction.length_squared() > 0.0001:
    camera_rig.snap_behind(direction, 0.0, t.camera_snap_seconds)
```
Esto garantiza que la cámara se alinee en el plano horizontal detrás del maniquí en la dirección de eyección, evitando desorientación espacial en secuencias aéreas de alta velocidad.

---

## Implementación Técnica (Hold)

- `world/helping_hand_hold.gd` (`HelpingHandHold extends Node3D`): **no hereda ni comparte nada con la
  GreenJumpZone**. Solo se le parece: tiene su propia búsqueda, su propio zarcillo (`VfxTether`) y sus
  propios knobs (grupos *Zarcillo* y *Columpio* en el inspector). Lo único en común es la punta
  `GreenJumpZoneTetherTip`, que es un componente: le avisa a su `zone` por duck typing
  (`is_pulling_player`, `on_tether_tip_interacted`).
- **El zarcillo cuelga**, así que la mano le pasa a su `VfxTether` su Z local como `wave_up` (eje del plano de la ondulación). Con el `UP` por defecto, una cinta casi vertical tiene `forward × UP` casi nulo y el plano giraba de golpe con el mínimo vaivén: la onda saltaba en vez de serpentear como la del pull.
- **Las dos áreas** cuelgan debajo de la mano y se cortan en su plano YZ local: el **inicio** hacia −X y
  el **final** hacia +X. Cada una es su propio tronco de pirámide y se edita aparte (grupos *Area inicio*
  y *Area final*): `*_length` (cuánto baja), `*_near_width` / `*_far_width` (cuánto se abre hacia su lado
  desde el corte, junto a la mano y abajo), `*_near_depth` / `*_far_depth` (grosor sobre Z). El debug
  dibuja el inicio en verde y el final en amarillo. La búsqueda es matemática (`area_at`), sin Area3D.
- **El recorrido** empieza donde te agarraste y **termina donde termina la hitbox del final**: la mano te
  gira alrededor de su eje Z local, a tu radio, y el final es el último punto de ese arco que sigue
  adentro del perfil XY del área final (`_end_angle`). Si el arco no toca el área (es más corta que tu
  distancia), el final es tu espejo. Con `bidirectional` el final también te busca, y desde ahí te lleva
  al borde del inicio.
- **El sentido lo decide el área por la que entraste**, no dónde estás al engancharte: entrás por el
  inicio y te lleva al final aunque al apretar L1 ya estés pisando el final (y al revés con
  `bidirectional`). La mano recuerda la primera área que tocaste (`_entered_area`) y la olvida al salir
  de las dos o al soltarte. Si te enganchás sin haber pasado por un área, decide el lado en que estás.
- **No es un agarre del Brazo.** `PlayerArmGrab` es autoridad total y corta el wall slide; la mano no.
  Al engancharla queda en `Player.holder`, y el Player la llama **después de su move**
  (`holder.constrain(self)`, junto a la correa del filo): el jugador ya corrió todo su ciclo y la mano
  solo lo pone sobre el arco, deslizando contra lo que toque.
- **Wall slide llevado**: el slide sigue vivo pero el rumbo es el de la mano. `constrain` llama a
  `PlayerWallSlide.carry(velocidad)`: el encare y la mira apuntan al movimiento real a lo largo del muro
  y la caída propia del slide no se acumula (sin esto el jugador miraba a plomo hacia abajo).
- **La rapidez** a lo largo del arco sale de la tuya al engancharte, mapeada como el riel:
  `entry_speed_min`–`entry_speed_max` → `swing_speed_min`–`swing_speed_max`, y desde ahí acelera
  siempre a `swing_acceleration` (60 m/s²). Al llegar te suelta por la
  tangente, y esa salida se mapea igual: `exit_speed_min`–`exit_speed_max` (10–20 m/s). Si te suelta
  en pleno wall slide, la salida se le entrega al slide (`PlayerWallSlide.launch_along`): arranca con
  ese rumbo y rapidez ya en la fase de caída y se drena como cualquier slide; si no, su propia rampa
  la pisaba y salías lento.
- **La bola y el Brazo**: la mano sostiene la bola (la punta del zarcillo) y de la bola a ti va la cuerda
  del Brazo — `PlayerArmGrab._update_tether` la dibuja mientras haya `Player.holder`. Mano, bola y
  jugador van en línea. La punta que te busca se frena `arm_min_length` antes de llegarte, así siempre
  se ve el brazo agarrado de la bola.
- **Se ve columpiando** *(2026-12-10, pedido de Tutupa)*: llevado por la mano el maniquí usa la capa del
  colgado del Brazo (`PlayerAnimationController._update_arm_hang_visual`): `Start_Swinging_<dir>_Inicio`
  y después su `_During`, alineado a la recta bola → manos (`PlayerArmGrab.hang_rope_pivot` devuelve la
  bola). Quieto en el arco, `Hanging`. Pegado a una pared sigue viéndose el wall slide.
- **Se suelta** al llegar al final, o antes si el jugador **suelta L1** (`arm_attack`: te suelta donde
  estés, con la salida puesta) o salta (se lleva la rapidez del recorrido, salvo
  en wall slide, donde el salto es el rebote), hace dash, se agarra de otra cosa, lo stunean, respawnea,
  o la geometría lo deja a más de `break_distance` del arco. Al soltar vuelve a buscar tras `cooldown`.
- **Viaje** (`travel_enabled`, apagado por defecto): la mano viaja a `destination` a `speed` mientras te
  lleva, y termina su recorrido aunque ya te haya soltado; el siguiente enganche la devuelve.
- Desde Blender: `egoist_tipo = mano_hold`, `velocidad` → `speed`; el hijo `destino` prende el viaje.

> [!todo] Pendiente de feel (2026-10-15)
> Verificado en vivo (2026-10-15): enganchada en el inicio pasa por debajo y termina en el borde del área
> final, con la cuerda fija, y te suelta por la tangente (15 m/s hacia arriba y afuera). Enganchada en
> pleno wall slide sigue el arco con el slide vivo y la mira acompaña el movimiento. Falta que Tutupa lo
> pruebe jugando. Sin cámara propia por ahora.
