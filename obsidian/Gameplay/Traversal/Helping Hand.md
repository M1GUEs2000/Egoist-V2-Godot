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
system_status: E2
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
| **Hold (Mano que sostiene)** | `HelpingHandHold` (`world/helping_hand_hold.tscn`) | Busca al jugador como la del pull, pero al engancharla **no lo jala**: el jugador queda **colgado como péndulo** del zarcillo y la que viaja es la mano, hasta su `destino` a `speed`. Al llegar lo suelta con el impulso del vaivén y queda meciéndose ahí; el siguiente enganche la devuelve a donde nació. **No toma el cuerpo**: un wall slide sigue siendo wall slide, llevado por la mano. | E1 (falta feel) |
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

- `world/helping_hand_hold.gd` (`HelpingHandHold`): la mano y su zarcillo. Reusa la punta del pull
  (`GreenJumpZoneTetherTip`) y el `VfxTether`. La búsqueda es una **esfera** de `search_radius` alrededor
  de la mano (no el frustum de la zona verde).
- **No es un agarre del Brazo.** `PlayerArmGrab` es autoridad total y corta el wall slide; la mano no.
  Al engancharla queda en `Player.holder`, y el Player la llama **después de su move**
  (`holder.constrain(self)`, junto a la correa del filo): el jugador ya corrió todo su ciclo y la mano
  solo lo devuelve a la punta de la cuerda, deslizando contra lo que toque.
- **Péndulo**: la cuerda mide la distancia a la que la enganchaste (`rope_min_length`–`rope_max_length`).
  Se integra la dirección de la cuerda, como el cuelgue de `PlayerArmGrab`: la gravedad del jugador
  tangencial (`swing_gravity_scale`), el rezago contra el viaje de la mano (`swing_inertia`) y el
  rozamiento (`swing_damping`). Lo que traías al engancharla se vuelve vaivén. La gravedad propia del
  jugador no se acumula mientras cuelga.
- **Se suelta** al llegar al destino (con la velocidad del cuerpo colgado como momentum), o antes si el jugador salta, hace dash, se agarra de otra cosa, lo
  stunean, respawnea, o la geometría lo deja a más de `break_distance` de la mano.
- Exports propios de la pieza (no usa `GreenJumpZoneTuning`): `destination` (local), `speed`,
  `ease_seconds`, péndulo, búsqueda (`search_radius`, `tether_max_length`, transiciones), reposo, `break_distance`,
  `regrab_cooldown` y colores.
- Desde Blender: `egoist_tipo = mano_hold`, hijo `destino`, `velocidad` → `speed` (ver [[Niveles]]).

> [!todo] Pendiente de feel (2026-10-15)
> Verificado en vivo con la mano instanciada a mano: enganchada de costado cae por debajo de la mano, se
> mece de lado a lado apagándose y queda rezagada del viaje; saltar la suelta. Falta que Tutupa lo pruebe jugando, sobre todo enganchada desde un wall slide. Sin cámara propia
> por ahora.

---

## Datos Tuneables del Sistema

Configurados en `GreenJumpZoneTuning`:

| Knob | Default | Descripción |
|---|---|---|
| `search_enabled` | `true` | Enciende el frustum de búsqueda y el apéndice de la Helping Hand. |
| `search_distance` | `30.0 m` | Profundidad del volumen de búsqueda hacia cada lado. |
| `search_bidirectional` | `true` | Genera hitboxes independientes adelante (`SearchAreaFront`) y atrás (`SearchAreaBack`). |
| `tether_max_length` | `10.0 m` | Longitud máxima que puede estirarse la mano hacia el jugador. |
| `idle_tether_always_active` | `true` | Mantiene el apéndice visible en movimiento orgánico constante. |
| `idle_tether_length` | `4.5 m` | Longitud en reposo. |
| `idle_wander_speed` | `1.6` | Velocidad angular de las ondas armónicas en reposo. |
| `idle_wander_amplitude` | `1.2 m` | Amplitud y dispersión de la punta en reposo. |
| `seek_transition_time` | `0.2 s` | Tiempo para pasar de reposo a enfocar al jugador detectado. |
| `return_transition_time` | `0.35 s` | Tiempo para retomar reposo al salir del área de detección. |
| `pull_speed` | `35.0 m/s` | Velocidad de arrastre hacia el núcleo. |
| `snap_camera_on_launch` | `true` | Snap de cámara detrás del jugador al ser lanzado. |
| `camera_snap_seconds` | `0.0 s` | Duración del encuadre (0.0 = instantáneo). |

---

## Verificación Automatizada

- [check_green_jump_zone.gd](file:///c:/Users/Tutupa/Documents/Proyectos/Egoist/Godot/egoist-v-2/tools/check_green_jump_zone.gd): chequea instanciación, hitboxes duales, detección de esquinas en frustum y lógica de direcciones.
- [check_green_jump_zone_tether.gd](file:///c:/Users/Tutupa/Documents/Proyectos/Egoist/Godot/egoist-v-2/tools/check_green_jump_zone_tether.gd): prueba la interacción del tip, el ciclo de arrastre de `GreenJumpZoneTetherTip` y la emisión del lanzamiento.

---

## Relacionado

- [[Impulse Area]]
- [[Brazo]]
- [[brazo-interactuables|Interactuables del Brazo]]
- [[Bloques]]
- [[Wall Slide y Wall Jump]]
- [[Camara]]
- [[Colores de mundo]]
- [[Traversal]]
