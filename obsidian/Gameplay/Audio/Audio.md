---
title: Audio
tags:
  - egoist
  - gameplay
  - sistema
  - audio
status: active
system_status: E2
hito: H1
---

# Audio

Efectos de sonido del juego. Hoy es una primera pasada con sonidos del **400 Sounds Pack**,
elegidos por Tutupa (2026-11-25). No hay música ni mezcla por buses todavía.

## Implementado en Godot

| Pieza | Módulo | Nota |
|---|---|---|
| Disparo de sonidos | `Sfx` (`audio/sfx.gd`) | Helper estático, no autoload: crea un `AudioStreamPlayer3D` donde ocurre el evento y lo libera al terminar. Suena aunque el mundo esté congelado (hitstop, pausa del sweet spot). |
| Qué suena en cada evento | `SfxTuning` (`data/sfx_tuning.gd`, instancia `data/sfx_tuning.tres`) | Cambiar un sonido es arrastrar otro `.wav` al campo, sin tocar código. |
| Pasos | `PlayerFootsteps` (`player/player_footsteps.gd`, lo crea el Player en `_ready`) | Un paso cada `footstep_stride` metros sobre piso sólido **o pegado al muro en wall slide** (es un wall run). |

Los archivos viven en `assets/sound_effects/400_sounds_pack/`, por carpeta (`pasos`, `armas`,
`golpes`, `swings`, `salto_y_aterrizaje`, `wall_run`, `feedback`), en
`assets/sound_effects/free_sfx/` (`feedback`, `brazo`) los del pack FreeSFX, y en
`assets/sound_effects/weapons/` los de espada (`slash-viento.mp3`, `hit.mp3`, `clash.mp3`).

## Eventos

| Evento | Sonido | Dónde se dispara |
|---|---|---|
| Swing de arma, **conecte o no** (Player **y** enemigos) | `weapons/slash-viento.mp3` | `AttackGlue.begin_damage_window` y `WeaponBase.run_vertical_window`, al prender la hoja |
| Impacto de un golpe del arma (al conectar) | `weapons/hit.mp3` | `WeaponBase.register_weapon_hit`, sobre el `Hurtbox` golpeado |
| Parry / deflect (choque de armas / clash) | `weapons/clash.mp3` | `WeaponBase._on_parried`, sobre el `Hurtbox` parriado (o el arma) |
| Push | `golpes/kick` | `AttackGlue._push_target`, sobre el empujado |
| Sweet spot acertado | `free_sfx/feedback/retro_impact_metal_05` | `WeaponBase.arm_sweet_spot` |
| Salto, **todo tipo** | `swings/whoosh_1` | Piso, coyote, doble salto y apoyo del Brazo: `Player._start_jump_impulse`. Wall jump, Wall Bounce y Wall Bounce de pendiente: `PlayerWallSlide._fire_wall_jump` (al despegar, no al apretar). Rol, dash jump, stab, Brazo y bloque verde: `PlayerWallSlide.launch_from_support`. Rebote en enemigo con stick: `PlayerEnemyBounce._fire` |
| Dash (dodge, dashes de ataque) y empujón del dodge aéreo | `swings/swipe` | `PlayerDash._start_dash`; el empujón aéreo sale por `launch_from_support` pidiendo `Sfx.Event.DASH` |
| Sale el Brazo, de cualquier forma (agarre, golpe, tap de empujón, interactuable, Brazo-link) | `free_sfx/brazo/retro_magic_protection_25` | `PlayerArmGrab._spawn_reach_burst` (al salir la cuerda, tras la carga si la hay) y `start_link_reach` |
| Pasos sobre césped | `pasos/digital_footstep_grass_1..4`, al azar sin repetir el anterior | `PlayerFootsteps` |
| Pasos sobre cualquier otra cosa, y en el wall run | `pasos/foley_footstep_concrete_1..4`, igual | `PlayerFootsteps` |

**Qué es césped**: el piso que se pisa es el Terrain3D y la pendiente no llega a ser roca
(`grass_min_floor_normal_y`, 0.665 = el corte césped/roca del suelo de nivel_6). Ruinas,
plataformas y cualquier otro collider suenan a concreto, aunque estén apoyados sobre el terreno.

## Tuneables (`sfx_tuning.tres`)

| Campo | Rol |
|---|---|
| `swing`, `hit`, `parry`, `push`, `sweet_spot`, `jump`, `dash`, `arm_reach` + `*_volume_db` | Sonido de cada evento y su volumen en dB |
| `footsteps_grass` / `footsteps_concrete` | Listas de pasos; se sortea uno por paso |
| `footstep_volume_db` | Volumen de los pasos. Default 0, hoy -11 (lo bajó Tutupa): los `.wav` de pasos son ~18 dB más bajos que el salto o la espada |
| `footstep_stride` | Metros entre pasos. Default 1.6 |
| `footstep_min_speed` | Rapidez mínima en el piso (o en el muro) para que suenen pasos. Default 1 |
| `grass_min_floor_normal_y` | Normal mínima del piso para que el Terrain3D cuente como césped. Default 0.665 |
| `pitch_variation` | Variación de pitch al azar en cada sonido. Default 0.06 |
| `unit_size` / `max_distance` | Atenuación por distancia (`AudioStreamPlayer3D`). Default 12 / 80 |

## Pendiente

- Probar jugando el volumen relativo de cada sonido y la cadencia de los pasos (E2 → E3).
- Wall run, aterrizaje y choque de espadas: los `.wav` ya están elegidos en la carpeta, sin enganchar.
- Buses de audio (SFX / música) cuando entre la música.

## Relacionado

- [[Combate]]
- [[Traversal]]
