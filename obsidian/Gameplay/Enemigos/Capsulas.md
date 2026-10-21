---
title: Capsulas
tags:
  - egoist
  - enemigo
  - combate
  - sistema
status: active
system_status: E2
hito: H1
---

# Capsulas

Tres enemigos **sin animaciones ni clips**, del porte del Player (capsula de 1.95 m), que reparten
entre si los ataques de la [[Esfera]]: veloz, intermedio y fuerte. Igual que la esfera, son
**composicion** sobre `GroundedEnemy` (sin subclase, sin rig, sin ragdoll) y pegan con slash cards
y el aro de carga. Ningun `.gd` nuevo: todo es escena + `.tres`.

## Los tres tipos

La velocidad del **combo normal** (el de cerca, 3 golpes) se mide contra el combo de la esfera
(0.22 s por golpe = 100) y cambia por `step_time` de su secuencia; la de movimiento, contra el
intermedio = 100. El
movimiento por `chase_speed`/`strafe_speed`/`backpedal_speed` de `GroundLocomotion` (9 / 9 / 8 = 100).

| Tipo | Escena | Ancho (radio) | Combo | Movimiento | Especiales |
|---|---|---|---|---|---|
| Veloz | `enemies/capsulas/capsula_veloz.tscn` | 0.28 (flaca) | 120 % (`capsula_veloz_combo_sequence.tres`, 0.183 s) | 110 % (9.9 / 9.9 / 8.8) | Dash rapidisimo → combo aereo del lanzador |
| Intermedio | `enemies/capsulas/capsula_intermedia.tscn` | 0.4 (= Player) | 80 % (`capsula_intermedia_combo_sequence.tres`, 0.275 s) | 100 % (9 / 9 / 8) | Dash normal (el "ataque fuerte" amarillo de la esfera) |
| Fuerte | `enemies/capsulas/capsula_fuerte.tscn` | 0.6 (gordo) | 50 % (`capsula_fuerte_combo_sequence.tres`, 0.44 s) | 90 % (8.1 / 8.1 / 7.2) | Agarre con hold (`GrabAttack`), pusher y uppercut |

**Alcance del golpe**: la hoja (`MeleeAttack/Hand/Pivot/BladeHitbox`) mide 1.4 m de largo en el eje
radial (hacia afuera del cuerpo) en la veloz (esfera de radio 0.7, como la esfera). En la intermedia
(x2, 2.8 m) y la fuerte (x3.5, 4.9 m) es una capsula de radio 0.7 acostada en ese eje, con el borde
interior en el mismo lugar y estirada hacia afuera. Vale para todos los golpes melee de la capsula:
combo y especiales.

Color de cuerpo para distinguirlos en greybox: veloz celeste, intermedio amarillo, fuerte rojo.
El resto (IA veloz, esquive, percepcion, poise, vida) es el de la esfera.

## Dash rapidisimo → lanzador (veloz)

`capsula_veloz_dash_launcher_option.tres` tiene la banda, la carga (aro verde, 0.6 s) y el lunge del
dash lejos de la esfera (6..12 m, 11 m en 0.12 s, frena a 1 m). Su secuencia,
`capsula_veloz_dash_launcher_sequence.tres` es un gesto `auto_chain` de 4 pasos:

1. **Dash** (`damage_scale` 1.5, slash card larga, stun 1.5 s). Si conecta, su perfil sube **al
   Player** 5 m en el acto (`enemy_travel` con `ON_HIT`) y el paso se corta ahi mismo
   (`advance_on_hit`): asi el paso 2 arranca en el mismo instante y los dos suben juntos.
2. **Subida de la capsula** (`requires_previous_hit`): `player_travel` sube a la capsula 5 m desde
   el inicio del paso, y su hitbox abre recien al final (`hitbox_open` 0.85), cuando ya llego arriba.
3. Un golpe aereo. 4. Remate (`requires_previous_hit`): `enemy_push` a **-60°**, hacia adelante y abajo (30 m/s), que clava al Player contra el piso.

Si el dash falla, el paso 2 no sale y la capsula no sube: cada paso exige que el anterior conecte.

> [!important] Por que cada subida va donde va
> - La del **Player** cuelga del golpe del dash (`ON_HIT`) y no de un golpe posterior: `WINDOW_END`
>   solo mueve a quien conecta en ESA ventana, y tras un dash de ~90 m/s el Player queda fuera del
>   alcance de un segundo golpe.
> - La de la **capsula** va en su propio paso: `player_travel` (y `player_travel_at_window_end`) sale
>   conecte o no el golpe; el unico gate por impacto en datos es `requires_previous_hit` del paso.

## Ataques de la fuerte

Son tres ataques independientes, cada uno con su banda (ver [[Esfera]] para el pusher):

- **Agarre con hold** (`GrabAttack`, 8..16 m, aro morado): el proyectil de la esfera te jala hasta
  1.2 m del tirador y, al terminar el tiron, **te sostiene 1 s** pegandote un tick cada 0.33 s
  (3 ticks de 2 de daño, stun 0.5 s y `escape_fill` 0.5 cada uno). Knobs en el grupo "Hold del
  agarre" del `RangedAttack`: `grab_hold_duration` (0 = sin hold, la esfera lo tiene en 0),
  `grab_hold_tick_interval`, `grab_hold_tick_damage`, `grab_hold_tick_stun`. Mientras sostiene
  cuenta como ataque en curso; se corta si la capsula queda stuneada o muere.
- **Pusher** (`esfera_pusher_option.tres`, 3.2..5.5 m, aro naranja): empuja a 20°.
- **Uppercut** (`capsula_fuerte_uppercut_option.tres`, 3.2..5.5 m, aro rosa): el pusher con el
  empujon a **45°** (`capsula_fuerte_uppercut_sequence.tres`). Comparte banda y peso con el pusher.

## Reusa sin tocar

Las capsulas referencian `esfera_heavy_option`, `esfera_pusher_option`,
`esfera_charge_telegraph` y `esfera_grab_projectile.tscn` tal cual: tunear esos `.tres` cambia
tambien a la esfera. Si una capsula necesita su propio valor, se duplica el `.tres` con prefijo
`capsula_`.

## Pendiente

- Probar jugando los tres y tunear (anchos, alturas de la slash card pensadas para la esfera de 1 m,
  `hand_height` 0.9).
- No estan en ningun nivel: hay que instanciarlas a mano.

## Relacionado

- [[Escena Prueba Enemigos]] (para probar cada ataque a mano)
- [[Esfera]]
- [[Ataques Enemigos]]
- [[Enemigos]]
