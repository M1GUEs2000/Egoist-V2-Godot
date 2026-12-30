---
title: Arquitectura Godot
tags:
  - egoist
  - godot
  - arquitectura
  - sistema
status: active
system_status: E2
hito: H0
---

# Arquitectura Godot

Godot V2 es la version activa y la unica fuente de verdad tecnica.

## Stack

| Elemento | Valor |
|---|---|
| Motor | Godot 4.7 |
| Render | Forward Plus |
| Fisica | Jolt Physics |
| Lenguaje | GDScript tipado estatico |
| Entrada | `[input]` en `project.godot` |
| Camara | `CameraRig`, proyeccion ortogonal (ver [[Camara]] para los valores vigentes en `camera_tuning.tres`) |
| Datos tuneables | `Resource` + `.tres` en `data/` |
| Integracion IA | LimboAI v1.1.1 (`addons/limboai/`): unico motor de decision de enemigos |

## Estructura real

```text
audio/      Sfx (helper estatico de efectos de sonido; que suena en cada evento vive en data/sfx_tuning.tres): ver [[Audio]]
autoload/   WorldManager, GameManager (incluye F9 / F10: ida y vuelta a la Escena Prueba Enemigos / Escena Prueba IA; F1: lista de combos de la Espada, `ui/combo_list_overlay.gd`; F2: menu de debug con casillas para ver hurtbox del Player / de los enemigos y los golpes de cada lado, `ui/hitbox_debug_menu.gd`; F3: men? del Player con dashes, doble salto, Brazo, Wall Bounce y Landing Roll, persistentes en `user://player_debug.cfg` (`ui/player_debug_menu.gd`); F4: tipo del dummy Veloz / Intermedio / Pesado para Brazo-link, `ui/dummy_debug_menu.gd`; F6: camara libre (ver [[Camara]])), ComboTracker, AttackDirector (tokens de ataque de los enemigos, ver IA)
core/       World, WorldMembership, WorldSwitchTrigger, ActionWorldSwitchModifier, RiftSpawner
            WorldBurnPaint (helper estatico: viste las meshes de una pieza simple con world_burn)
combat/     Health, Hurtbox, Hitbox, InputBuffer, Poise, AttackGlue (base compartida player/enemigo), weapons/ (AttackSequenceRunner, AttackMovement)
data/       PlayerTuning, MaceTuning, WeaponTuning, StunSettings, PushSettings, GameTuning, AttackDirectorTuning, TraversalBlockTuning, WorldScanTuning, ArmTuning, CameraTuning, FloorSlideTuning
            weapons/sword/    SwordTuning + attacks/ (AttackSequence de cada gesto de la Espada)
            weapons/mace/     LEGACY: attacks/ (AttackSequence de cada gesto del Mazo; su MaceTuning sigue en data/)
            enemies/attacks/  AttackSequence de cada enemigo
player/     Player glue + Locomotion, Dash, Launcher, Meter, Finisher, Combat, LockOn, Arm, ArmGrab, ArmForearm (visual), Swing, WallSlide, EnemyBounce, AirKillReset, Stun, AnimationController
            LedgeHangLimbIK (ledge_hang_limb_ik.gd): IK de manos al filo y pies a la pared, colgado (ver Player)
enemies/    EnemyBase, GroundedEnemy, FlyingEnemy, LiftOrbEnemy (orbe de impulso), Perception, GroundLocomotion, attacks/ (MeleeAttack extends AttackGlue, RangedAttack, SlamAttack, Projectile, AttackLoadout)
            ai/       EnemyAIBlackboard, EnemyLimboTreeBuilder, tasks/ (hojas BTAction/BTCondition)
            ai_spec/  spec YAML del arbol: estados, blackboard, perfiles, hojas
            esfera/   EsferaEnemy y su proyectil de agarre (escenas sobre GroundedEnemy, sin clips)
            capsulas/ capsula_veloz / _intermedia / _fuerte (escenas sobre GroundedEnemy, sin clips)
ui/         HUD, ActionLoadoutMenu, PauseMenu (accion pause: pausa por GameManager)
visual/     CameraRig, CameraOcclusionFade, WorldVisual, LandingIndicator, WorldScan (driver de world_burn.gdshader)
            grass.gdshader + GrassPatch (cesped viejo) y grass_new/ (variante plantada por
            el Instancer de Terrain3D): ver Cesped
            terrain_grass/ (TerrainGrass, ControlsV2, shaders de suelo y lectura de alturas GPU): ver Cesped Terrain3D
            VfxInjector + la familia vfx_* (impactos, estallidos, onda de corte, trail): ver VFX
world/      test_scene, wall_slide_probe, movement_surface, checkpoint, respawn_zone, GreenJumpZone (zona verde de impulso / impulse_area), Helping Hand (zarcillos reactivos de asistencia / green_jump_zone_tether_tip), GridMapWorldBurn (afiliacion de mundo por tile), blocks, rifts, pickups, levels (niveles armados en Blender + level_import.gd, ver [[Niveles]]; levels/arena_combos es la [[Escena Prueba Enemigos]]; levels/arena_ia es la [[Escena Prueba IA]])
            stylized_3/ (ProceduralGrass y shader GPU compartido): ver Cesped procedural
            nivel_6_terrain/ (regiones de Terrain3D usadas por nivel_6.tscn): ver Cesped Terrain3D
            LedgeProbe (ledge_probe.gd): detecta bordes agarrables en la geometria, sin nodos (ver Ledge Grab)
            Platform (plataforma componible: viaje, giro y caida por exports) y sus presets
            MovingPlatform / FallingPlatform, que son la misma pieza con un toggle prendido
            interactables/    objetos que responden al Brazo: ArmInteractable (base con area propia),
                              ArmGrabPoint, ArmBar + ArmSpinBar / ArmCurvePrism, ArmRailGrab
            Mesh Libraries/   MeshLibrary de prototipado de los GridMap
tools/      checks headless enfocados: uno por contrato que NO falla en voz alta, con el nombre del
            sistema que vigila (check_attack_data, check_clash_vfx, check_sword_impact_vfx,
            check_slash_projectile, check_sword_trail, check_weapon_split...). generate_clip_names
            add_world_variants (crea las variantes _living/_dead de un item de MeshLibrary)
            check_world_tiles (cuantas celdas de cada GridMap cambian de mundo y cuantas son neutras)
            check_procedural_grass / check_ground_palette_sync (LOD, reciclaje y sincronizacion de suelo/cesped)
            fix_proto_variant_names (alinea el nombre del MeshInstance3D con el item a exportar)
obsidian/   esta boveda
```

## Estructura de la boveda

> [!important] Mapa maestro
> Cada nodo grande vive como carpeta con una nota indice del mismo nombre. Las subnotas viven dentro de esa carpeta. Usar wikilinks simples por nombre, no rutas, para que Obsidian pueda mover notas sin romper enlaces.

```text
obsidian/
  README.md
  Arquitectura Godot.md
  Metodologia V2.md
  tareas.md                 <- hub del seguimiento (ver seccion de abajo)
  Gameplay/
    Combate/Combate.md
    Traversal/Traversal.md
    Brazo/Brazo.md            <- + brazo-combate, brazo-traversal, brazo-interactuables
    Enemigos/Enemigos.md
    IA/IA.md
    Armas/Armas.md
    Areas/Areas.md
    Historia/Historia.md
    Exploracion/Exploracion.md
    Animacion/Animacion.md
    VFX/VFX.md
  Tareas/
    backlog.md              <- fuente de subtareas (plugin Tasks)
    hitos.md                <- los hitos H0-H5 en un solo nodo
    ideas.md                <- ideas potenciales, no comprometidas
  Decisiones/
  Arte/
  Migracion/
  Bases/
    Sistemas.base           <- #sistema por estado E0-E4
    Hitos.base              <- #sistema por hito
```

## Seguimiento de tareas

El seguimiento tiene **dos niveles** y se navega desde el hub [[tareas]]:

- **Nodos (Sistemas)** — las notas `#sistema` (Combate, Enemigos...) con su `system_status` (E0-E4) y su `hito`. Son el "dueño" del trabajo. Se ven en [[Sistemas.base]] (por estado) y [[Hitos.base]] (por hito).
- **Subtareas** — el detalle, con el **plugin Tasks**: lineas `- [ ]` en `Tareas/backlog.md`. La **etapa** de cada tarea es su casilla y sigue el ciclo E0-E4: `[ ]` Por implementar · `[/]` Implementacion · `[t]` Tuning · `[f]` Tuning final · `[x]` Completada. Una tarea puede llevar **uno o mas nodos** como `[[wikilink]]` al final; su hito sale del nodo. Cambiar de etapa = clic en la casilla. El board por etapa y las vistas por nodo son queries ```tasks en [[tareas]].
- Ademas: `Tareas/hitos.md` (los hitos H0-H5 y el roadmap) e `Tareas/ideas.md` (ideas no comprometidas).

Los custom statuses del plugin viven en la config local (`.obsidian/`, no versionada). Ver [[Metodologia V2]] para el ciclo E0-E4 y las reglas de promocion.

## Indice de nodos de gameplay

| Nodo | Carpeta | Subnotas registradas |
|---|---|---|
| [[Combate]] | `Gameplay/Combate/` | [[Meter]], [[Meter Boost]], [[Input Feel]], [[Lock On]], [[Mover y Floater]], [[Taps Direccionales]], [[Sweet Spots]], [[Finisher]] |
| [[Traversal]] | `Gameplay/Traversal/` | [[Movimiento Base]], [[Valores Traversal]], [[Dash y Airdash]], [[Launcher y Aire]], [[Momentum y Bump]], [[Push]], [[Wall Slide y Wall Jump]], [[Ledge Grab]], [[Floor Slide]], [[Plataformas]], [[Plataformas Moviles]], [[Plataformas Caedizas]], [[Rebote en Enemigos]], [[Reset Aereo por Kill]], [[Checkpoints]], [[World Switch]], [[Bloques]], [[Cadenas]], [[Occlusion Fade de Camara]], [[Landing Indicator]], [[Impulse Area]], [[Helping Hand]], [[Colores de mundo]] |
| [[Brazo]] | `Gameplay/Brazo/` | [[brazo-combate|Brazo Combate]], [[brazo-traversal|Brazo Traversal]], [[brazo-interactuables|Interactuables del Brazo]], [[Helping Hand]] |
| [[Enemigos]] | `Gameplay/Enemigos/` | [[Modelo de Enemigo]], [[Mascaras y Cordura]], [[Hostilidad]], [[Afiliacion de Mundo]], [[Estados de Combate Enemigo]], [[Stun]], [[Ataques Enemigos]], [[Ecosistema Vivo]], [[Sinergia de Combinacion]], [[Objetos Golpeables]], [[Roster Enemigos]], [[Melee Living]], [[Ranged Dead]], [[Armored Enemy]], [[Orbe de Impulso]], [[Esfera]], [[Capsulas]], [[Jefes]], [[Escena Prueba Enemigos]] |
| [[IA]] | `Gameplay/IA/` | Arbol de decision (LimboAI), percepcion, locomocion y ataques. Subnota: [[Comportamientos]]. |
| [[Camara]] | `Gameplay/Camara/` | Sin subnotas — nota unica. |
| [[Armas]] | `Gameplay/Armas/` | [[Espada]], [[Shiryu]], [[Dagas]], [[Saturno]], [[Mazo]] (legacy), [[Punos]] (fuera) |
| [[Areas]] | `Gameplay/Areas/` | [[Playa]], [[Castillo]], [[Averno]], [[Final]] |
| [[Historia]] | `Gameplay/Historia/` | Lore, mascaras, NPCs y final. |
| [[Exploracion]] | `Gameplay/Exploracion/` | Runas, consumibles, secretos y rutas opcionales. |
| [[Animacion]] | `Gameplay/Animacion/` | Pipeline UAL y piloto animado de enemigos H1; retarget/personaje final H3. Subnotas: [[Player]] (locomocion, ninja jump, slide), [[Animacion Espada]], [[Animacion Mazo]]. |
| [[VFX]] | `Gameplay/VFX/` | Capa de efectos visuales: contrato `VfxInjector`, reproductores y bundles. Subnotas: [[Trail]] (estela de la hoja), [[Afterimages]] (siluetas al gastar barra). |

## Indice de cesped

[[Cesped]] documenta las variantes y enlaza [[Cesped procedural]] (sandbox de escena 3)
y [[Cesped Terrain3D]] (nivel_6, ControlsV2 y suelo sincronizado). Sus recursos de distribucion
son `data/procedural_grass_tuning.gd` / `.tres` y `data/terrain_grass_tuning.gd` / `.tres`.

## Registro del roster de armas

> [!warning]
> Roster *(2026-12-29)*: [[Espada]], [[Shiryu]], [[Dagas]] y [[Saturno]]; ver [[Armas]]. El [[Mazo]] es **legacy** desde 2026-10-28 (fuera del juego; su codigo en `combat/weapons/mace/` no se mantiene). No usar Capa, Ruedarang ni Latigo como armas activas de V2.

## Patrones obligatorios

| Problema | Patron Godot |
|---|---|
| Estado global fino | Autoload sin logica pesada (`WorldManager`) |
| Comportamiento componible | Nodo hijo con `setup(body)` |
| Datos tuneables | Resource `.gd` + instancia `.tres` |
| Eventos | Senales tipadas |
| Contratos opcionales | `has_method()` + grupos |
| Golpeables | `Hitbox`/`Hurtbox`, grupo `hurtbox`, no interfaces C# |
| Gate del stun | `Poise`: el golpe come poise, el stun entra al quebrar la reserva (ver [[Stun]]) |
| Swing de arma | Nodo `Hand` que orbita al player + `Pivot` rigido que sostiene la hoja (ver [[Combate]]) |
| Direccion de un golpe recibido | Se calcula desde el ATACANTE, salvo los golpes que VIAJAN (proyectiles), que la fuerzan desde su trayectoria con `override_next_hit_direction` (ver [[Stun]]) |
| UI | `CanvasLayer`/Control que escucha senales |
| Tuneables legibles | Todo `@export` de tuning lleva comentario `##` encima (tooltip en el inspector: que hace, unidades, efecto) |
| Tuning de un arma | Inspector agrupado por tipo de ataque, nunca por tipo de dato: un perfil por golpe y por cuerpo (ver [[Armas]]) |
| Motor de un ataque | `AttackGlue` es la base compartida (hitboxes, ventana de daño, push, rutina); `WeaponBase` (player) y `MeleeAttack` (enemigo) la extienden. Encadenado (`AttackSequenceRunner`) y movimiento (`AttackMovement`) son nodos hijos que solo le hablan al glue (ver [[Armas]] > Donde vive que cosa) |

## Verificacion

```powershell
$GODOT="C:/Users/Tutupa/Downloads/Godot_v4.7-stable_win64.exe"
& $GODOT --headless --path . --import
& $GODOT --headless --path . --quit-after 2
```

Cuando un contrato puntual necesita comprobarse, se escribe un script enfocado en `tools/`
(ver `tools/check_attack_data.gd`) y se corre con `--headless --script`. Es un check de una
cosa concreta; el feel lo aprueba Tutupa jugando.

## Relacionado

- [[Metodologia V2]]
- [[Integraciones]]
- [[Combate]]
