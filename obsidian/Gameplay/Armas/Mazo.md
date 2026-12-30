---
title: Mazo
aliases:
  - Morningstar
tags:
  - egoist
  - gameplay
  - arma
  - combate
  - legacy
status: legacy
system_status: E2
hito: H2
---
	
# Mazo / Morningstar

> [!warning] Legacy *(2026-10-28, decision de Tutupa)*
> El Mazo **ya no va a estar en el juego**; su lugar lo toma [[Saturno]] *(2026-12-29)*. Esta nota queda como registro historico de lo que se
> construyo. El codigo sigue en el repo pero no se mantiene: no tiene slash cards y su hoja todavia
> depende de la animacion, que la Espada ya no usa (ver [[Slash Card]]). No usarlo como referencia
> de diseno nuevo.

Arma de mas dano. Controla masas. Tiene bastante knockback. Tumba a los enemigos. Velocidad lenta.

## Terrestre

| Input                 | Descripcion                                                                                                                                                                                                                              |
| --------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| X X X                 | Swing horizontal, swing horizontal, smash vertical con AOE.                                                                                                                                                                              |
| X X espera X X        | Swing horizontal, swing horizontal, tres smash verticales. Todos con AOE.                                                                                                                                                                |
| X cargado (3 niveles) | Das vueltas y golpeas. 1 carga = 1 vuelta, 2 cargas = 2 vueltas, 3 cargas = 3 vueltas. Gasta 1 barra por nivel; si no alcanza el meter, degrada al nivel maximo pagable.                                                                 |
| X cargado sweet spot  | Acertar la ventana duplica las vueltas del nivel cargado: 2, 4 o 6. Las vueltas de la version con sweet spot congelan en vez de empujar; el remate final es el mismo.                                                                    |
| Y cargado             | Paso corto hacia adelante con el launcher armado durante el paso: si el paso choca con un enemigo, se activa ahi; si no toca a nadie, cubre igual el final. Eleva enemigos pero no al jugador.                                           |
| Y cargado sweet spot  | Suma un shockwave tras el launcher: segunda ventana, mas ancha y que eleva mas alto.                                                                                                                                                     |

## Aereo

| Input                | Descripcion                                                                                                                                                                                                                              |
| -------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| X                    | Combo de 2: golpe con el mango (sin push) y luego cabezazo con knockback hacia adelante.                                                                                                                                                  |
| X cargado            | Caes con un ataque AOE.                                                                                                                                                                                                                  |
| X cargado sweet spot | Agrega una vuelta final que congela a los golpeados y extiende tu tiempo en el aire.                                                                                                                                                     |
| Y cargado            | Caida diagonal con AOE: al conectar, el enemigo sale por un arco balistico y vos rebotas hacia atras por el tuyo. Gasta 1 barra; sin barra cae al combo aereo normal.                                                                    |

## Estado Godot

`Mace extends WeaponBase` en `combat/weapons/mace/mace.gd`: coreografia propia sobre el motor
generico, sin heredar de [[Espada]].

**Todos sus golpes son datos.** Los dos combos, las tres vueltas del X cargado, el ground pound
aereo y los dos launchers de Y corren por `WeaponBase.run_attack_sequence`: cada gesto es un
`AttackSequence` en `data/weapons/mace/attacks/`, apuntado desde `mace_tuning.tres`. Ver
[[Armas]] > Los combos tambien son datos.

En `mace.gd` queda solo lo que no es dato: si el gesto cuesta barra, que nivel de carga salio, si
exige estar en el aire, y las dos primitivas que un `AttackStep` no puede expresar — el `force_dash`
del paso corto del Y terrestre (desplazamiento con i-frames y `pass_through`, no un Mover) y la
caida recta del ground pound, que escribe `vertical_velocity` directo como excepcion viva del
[[Plan Autoridad Vertical]].

- **El nivel de carga elige secuencia**: `charged_x_level_sequences` es un array indexado por nivel,
  resuelto por `Mace.charge_level()` desde `InputBuffer.held_duration()`. Gasta 1 barra por vuelta
  real: cargar a nivel 3 con 2 barras corre el nivel 2; sin barra cae al tap normal.
- **El sweet spot es el timing de la ventana** (`WeaponTuning.in_sweet_spot`), igual que en la
  Espada, y viaja a la secuencia como `with_meter`. Cada secuencia declara su premio con
  `repeat_with_meter`, asi que las vueltas duplicadas, el shockwave del Y y la vuelta congelante del
  X aereo son tuning, no codigo.
- **El launcher del Y terrestre y su shockwave son pasos con `uses_vertical_hitbox`**: el
  `AttackClip` de cada uno declara cuando abre su ventana y cuanto dura, y su perfil eleva al Enemy
  en `BEFORE_DAMAGE` — antes del dano, para que el Stun del mismo golpe ya lo vea en el aire y abra
  juggle. El slot del Player queda vacio: "eleva enemigos pero no al jugador".
- **Los dos arcos del Y aereo salen del solver balistico de `PushSettings`**: el del Player por el
  `pusher` de su `MoverSettings`, el del enemigo por `enemy_push`. La caida corta al conectar
  (`advance_on_hit`). `air_y_sequence` en `null` apaga el gesto y sostener Y en el aire cae al combo
  aereo.
- **Congelar no es un verbo nuevo**: reusa el stun existente (`StunSettings` con power/duracion
  altos, mode STILL) — ver [[Combate]].
- El hang del jugador al conectar un golpe aereo lo da el `air_hit_player_floater` propio del Mazo,
  mas largo que el de la Espada porque pega menos veces y cada golpe pesa mas.
- Sus golpes los dibuja la animacion: el hitbox cuelga del hueso de la mano y el tramo de clip lo
  declara el `AttackClip` del paso (ver [[Contrato AttackClip]]).
- **El combo aereo no tiene animacion propia**: reusa los tramos del combo terrestre, asi que se ve
  como un combo terrestre en el aire. Set aereo propio pendiente (ver [[Animacion Mazo]]).
- `mace.tscn`: visual de palo con bola. `LauncherHitbox` es el area de los dos launchers de Y;
  `AirDiscHitbox` es el disco de los golpes aereos normales. Sin `ChargedDashHitbox`: el Mazo no
  tiene dash cargado ofensivo tipo Espada.
- Los impactos usan `VfxMaceImpact` como `hit_vfx_scene`: flash, anillo de choque procedural y
  escombros, para que el Mazo lea peso. Ver [[VFX]].
- Instanciado como hijo del Player en `player.tscn`; se equipa a un slot desde el overlay de loadout
  (`Tab`, ver [[Combate]]).

## Tuning

`MaceTuning` (instancia `data/mace_tuning.tres`) sigue la organizacion por tipo de ataque de
[[Armas]]. Los campos que quedan sueltos son los que NO son la forma de una cadena: el input de
carga (`charge_level_step`, `max_charge_level`), el paso corto del Y (`ground_y_dash_distance`,
`ground_y_dash_duration`), el shape del launcher (`ground_y_launcher_size`,
`ground_y_launcher_deals_damage`) y la caida del ground pound (`air_smash_fall_speed`,
`air_freeze_extra_hang_time`). Todo lo demas —clips, dano, stun, vueltas, empujones— vive en los
`AttackSequence`.

`tools/check_mace_data.gd` valida contra los `.tres` reales que los siete gestos resuelvan y que la
cuenta de golpes por variante sea la de las tablas de arriba.

## Pendiente

- Probar jugando cada fila de las dos tablas contra un `HitDummy`/enemigo. Nada del arma tiene
  aprobacion de feel todavia.
- Tunear el Y cargado aereo: sus numeros son un primer pase sin jugar, y el move es nuevo.
- Re-tunear el dano de cada cadena con `damage_scale`: cada paso abre su propia ventana, asi que un
  combo de N pasos cobra N veces.
- Tunear `meter_gain_on_hit` / `meter_gain_on_kill` propios del Mazo (hoy iguales a los de la
  Espada). Su `swing_time` es mas largo, asi que a igual ganancia por golpe genera meter mas
  lento — decidir si eso es identidad o desventaja. Ver [[Meter]]. *(2026-07-28)*
- Definir si el Y cargado terrestre recupera niveles de carga. Lo del meter ya se decidio: gasta
  1 barra. *(2026-07-28)*

Las verificaciones abiertas del Mazo viven en el board de tareas ([[tareas]]).

## Relacionado

- [[Armas]]
- [[Combate]]
- [[Plan Autoridad Vertical]]
