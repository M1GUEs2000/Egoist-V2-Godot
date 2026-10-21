---
title: Checkpoints
tags:
  - egoist
  - gameplay
  - sistema
  - traversal
status: active
system_status: E2
hito: H1
---

# Checkpoints

Un checkpoint reemplaza el punto al que vuelve el Player con `return_to_spawn()`. Se activa una
sola vez al atravesarlo durante la escena actual; el ultimo activado es el respawn vigente.

## Implementado en Godot

- `world/checkpoint.tscn`: `Area3D` reutilizable e invisible en juego.
- `world/checkpoint.gd`: detecta al `Player`, llama `Player.set_respawn_transform()` con el
  transform de `SpawnPoint` y emite `activated(player)`.
- `data/checkpoint_tuning.tres`: declara el VFX de activacion y su paleta.
- `Player.return_to_spawn()`: conserva el teletransporte y las cancelaciones de movimiento; solo
  lee el transform actualizado por el checkpoint, emite `respawned(offset)` y la `CameraRig`
  conserva su offset respecto al Player y reancla su seguimiento vertical de inmediato.

## Zonas de respawn

`world/respawn_zone.tscn` es un `Area3D` reutilizable para vacíos o límites del nivel. Al tocarla,
el Player vuelve al checkpoint vigente. Se muestra roja y semitransparente solo en el editor; en
juego no renderiza. Sus dimensiones `Width`, `Length` y `Height` se aplican a la colisión y al
volumen de edición, con un máximo de 500 m por eje.

## Respawn de enemigos

El boton de respawn (`return_to_spawn`, Select) tambien devuelve a los enemigos: los vivos se
liberan y todos se reinstancian desde su escena, en el transform con que aparecieron.
`enemies/enemy_respawn.gd` (`EnemyRespawn`, estatico) los anota en `EnemyBase._ready` y
`Player._unhandled_input` llama `respawn_all()` despues de `return_to_spawn()`.

- Caer en una `RespawnZone` **no** respawnea enemigos: solo el boton.
- Solo cuentan los enemigos guardados en un `.tscn` del nivel; los que spawnea codigo en runtime
  (rifts, sembrador) no vuelven.
- Los overrides de la instancia en el nivel (fuera del transform) no se conservan.
- No revierte el mundo: si la muerte de un enemigo cambio de mundo, el mundo queda como esta.

## Colocacion y volumen

Instanciar `checkpoint.tscn` como hijo de la escena de nivel y colocar su raiz a ras del suelo.
`SpawnPoint` define posicion y orientacion del respawn; `VfxOrigin` define el origen del feedback.

El inspector expone `Area > Width`, `Length` y `Height` (10 m por defecto). Los tres actualizan a
la vez la colision y el volumen azul semitransparente del editor. El volumen se oculta al correr el
juego y cada instancia mantiene sus propios valores al duplicarse.

## Feedback

La activacion reproduce `VfxSweetSpotActivate` mediante `VfxInjector.spawn_impact_recolored()`.
`CheckpointTuning` lo recolorea a azul oscuro y deja los valores de escala y emision tuneables. El
efecto confirma el respawn; no altera combate, vida ni mundo.

## Relacionado

- [[Traversal]]
- [[VFX]]
- [[Areas]]
