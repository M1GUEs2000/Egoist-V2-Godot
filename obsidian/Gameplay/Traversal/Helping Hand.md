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
| **Hold (Mano que lleva)** | `HelpingHandHold` (`world/helping_hand_hold.tscn`) | Es el pull sin el área: busca igual (mismo tuning), con un solo frustum hacia abajo **partido en dos mitades**. Al engancharla **no te jala**: es un organismo que **siempre te columpia de donde te agarraste al lado espejo**, por debajo de la mano; de qué mitad entraste dice a qué lado vas. Agarrarte cerca del medio es un arco corto, desde el borde uno largo; solo cambia la rapidez. Al final te suelta por la tangente. Opcional (`travel_enabled`): la mano además viaja a su `destino`. **No toma el cuerpo**: un wall slide sigue siendo wall slide. | E1 (falta feel) |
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

- `world/helping_hand_hold.gd` (`HelpingHandHold extends GreenJumpZone`): es **la misma pieza que el
  pull** —mismo `GreenJumpZoneTuning`, mismo frustum de búsqueda, mismo zarcillo en reposo, mismas
  transiciones y la misma punta `GreenJumpZoneTetherTip`— pero con **un solo frustum mirando hacia
  abajo** (la mano cuelga y te busca debajo) y **sin el área**. La zona arma toda su búsqueda sobre un
  marco local (`_search_frame`, identidad en la zona) y `_is_bidirectional`; la hold gira ese marco
  para que la cara frontal apunte a −Y y fuerza un solo lado. Sin el área:
  su escena no trae la caja verde (colisión, volumen ni flecha), así que no hay wall jump por entrar.
  Solo cambia lo que pasa al engancharla: `on_tether_tip_interacted` arma el columpio en vez de arrancar
  el arrastre al centro. El pivote es el origen de la cara de la mano.
- **El frustum partido**: las dos mitades se cortan sobre el eje X local de la mano (hitboxes propias en
  `_update_search_hitboxes` y la línea del corte en el debug). El final es el espejo del inicio sobre ese
  plano (`_mirror`).
- **No es un agarre del Brazo.** `PlayerArmGrab` es autoridad total y corta el wall slide; la mano no.
  Al engancharla queda en `Player.holder`, y el Player la llama **después de su move**
  (`holder.constrain(self)`, junto a la correa del filo): el jugador ya corrió todo su ciclo y la mano
  solo lo devuelve a la punta de la cuerda, deslizando contra lo que toque.
- **El columpio no es física: es un recorrido.** La mano SIEMPRE te lleva del inicio al final por el arco
  más corto (por debajo), a la distancia exacta a la que te agarraste. La rapidez a lo largo del arco sale
  de la tuya al engancharte, mapeada como el riel: `entry_speed_min`–`entry_speed_max` →
  `swing_speed_min`–`swing_speed_max`. Al llegar te suelta por la tangente (`exit_speed_scale`).
- **La bola y el Brazo**: la mano sostiene la bola (la punta del zarcillo) y de la bola a ti va la cuerda
  del Brazo — `PlayerArmGrab._update_tether` la dibuja mientras haya `Player.holder`. Mano, bola y
  jugador van en línea. La punta que te busca se frena `arm_min_length` antes de llegarte, así siempre
  se ve el brazo agarrado de la bola.
- **Se suelta** al llegar al final, o antes si el jugador salta (se lleva la rapidez del columpio, salvo en
  wall slide, donde el salto es el rebote), hace dash, se agarra de otra cosa, lo stunean, respawnea, o
  la geometría lo deja a más de `break_distance` del arco. Al soltar vuelve a buscar tras el
  `trigger_cooldown` del tuning, como el pull.
- **Viaje** (`travel_enabled`, apagado por defecto): la mano viaja a `destination` a `speed` mientras te
  columpia, y termina su recorrido aunque ya te haya soltado; el siguiente enganche la devuelve.
- Desde Blender: `egoist_tipo = mano_hold`, `velocidad` → `speed`; el hijo `destino` prende el viaje.

> [!todo] Pendiente de feel (2026-10-15)
> Verificado en vivo (2026-10-15): enganchada desde la mitad izquierda pasa por debajo y llega al espejo
> derecho con la cuerda fija, y te suelta por la tangente hacia arriba; desde la mitad derecha el arco
> es más corto y va a la izquierda. La cuerda del Brazo se dibuja de la bola al muñón. Falta que Tutupa
> lo pruebe jugando, sobre todo enganchada desde un wall slide. Sin cámara propia por ahora.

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
