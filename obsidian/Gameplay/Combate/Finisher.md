---
title: Finisher
tags:
  - egoist
  - gameplay
  - sistema
  - combate
status: active
system_status: E2
hito: H1
---

# Finisher

Un ataque cargado, de sweet spot o pagado con meter (RT) **no mata a mitad de camino**. Si un golpe del
gesto deja al enemigo en 0, la muerte queda retenida y se cobra recien cuando el gesto termina. Asi
los golpes que faltan, el launcher y el remate le siguen pegando a un cuerpo vivo. *(2026-09-29)*

> [!example] El caso que lo motiva
> Cargado de dos golpes de 5, enemigo con 5 de vida. Antes moria en el primero y el segundo le pegaba
> al aire. Con Finisher el primero lo deja en 0, el segundo lo sigue golpeando y muere al cerrar el
> gesto.

## Que gestos califican

Los mismos tres ejes que `WeaponBase.is_empowered_hit()`: el gesto **costo barra** (cargados), salio
en **sweet spot**, o es la **variante RT** de un tap. Los taps y combos normales matan como siempre.

## Cuando muere

| Caso | Muerte |
|---|---|
| El gesto termina (su arma ya no tiene nada corriendo en esa rutina) | En el acto |
| El gesto se **corta** (dodge, te pegan, otro ataque, cambio de arma) | `finisher_cut_death_delay` (0.5 s) despues del corte |
| Un efecto del gesto sigue vivo despues de la rutina | Al terminar ese efecto (ver abajo) |
| Tope de seguridad | `finisher_max_hold` (3 s) desde que se retuvo, pase lo que pase |

"Terminado" es que no quede nada del gesto en pantalla: cadena del runner, ventana de dano de la
hoja o vertical, recorrido del Player (Mover o dash) o move propio del arma
(`WeaponBase.is_gesture_running`).

**Efectos que siguen despues de la rutina.** El launcher del sweet spot del X cargado de suelo sale
por un timer propio de cada enemigo. Mientras espera y mientras sube, lo mantiene retenido con un
`pin`: el enemigo sube los 5 m y muere arriba. Las pasadas del sweet spot del X cargado **aereo**
(`Sword._run_dash_air_sweet`) hacen lo mismo: el enemigo no muere hasta la ultima pasada, aunque la
rutina del paso ya haya cerrado. El `unpin` va despues del float de cierre, asi lo que dispare la
muerte (el impulso del [[Orbe de Impulso]]) corta ese float en vez de quedar pisado.

> [!important] Retener gana sobre toda fuente de dano
> Mientras esta retenido, nada lo mata: ni el Brazo, ni un hazard, ni otro enemigo. La retencion
> vive en `Health`, no en el arma. Un enemigo retenido sigue siendo golpeable y reacciona al stun y
> a los Movers, pero **no ataca** (`EnemyBase.can_attack`).

## Premios por kill

Se cobran **al liberar**, con el arma del gesto que lo retuvo (`WeaponBase.reward_kill`): reset
aereo por kill (si el Player esta en el aire en ese momento) y progresion del arma. El meter por kill
no aplica, porque todo Finisher costo barra. Es la misma regla de antes: los golpes que gastaron meter
no acreditan meter.

## Donde vive

| Pieza | Modulo |
|---|---|
| Retencion de la muerte | `Health.hold_death` / `release_death` / `is_death_pending` |
| Gancho antes del dano | `Hurtbox.receive_hit` → `before_dealing_hit` del atacante (verbo en el docstring de `Hurtbox`) |
| Decidir, vigilar y liberar | `PlayerFinisher` (`player/player_finisher.gd`, hijo `Finisher` del Player, creado por codigo) |
| Si el gesto califica / sigue vivo | `WeaponBase.is_finisher_gesture` / `is_gesture_running` |
| Knobs | `WeaponTuning`, grupo Finisher: `finisher_enabled`, `finisher_cut_death_delay`, `finisher_max_hold` |

## Verificacion

Estado **E2**: verificado por MCP en el juego corriendo, con un enemigo de vida para un golpe.

- **X cargado de suelo:** queda en 0 al primer contacto (0.025 s) y muere al cerrar el recorrido (0.235 s).
- **Corte con `cancel_routines`:** muere 0.53 s despues del corte.
- **Sweet spot:** retenido durante la espera y la subida; sube 5 m y muere arriba.

Falta que Tutupa lo juegue.

> [!warning] Sin probar jugando
> - Un enemigo que muere en pleno vuelo (el remate diagonal de la Y cargada aerea) muere cuando
>   termina el gesto del Player, no cuando aterriza.
> - La onda de corte del RT retiene solo si impacta mientras el gesto sigue vivo; si llega despues,
>   mata normal.

## Relacionado

- [[Combate]]
- [[Sweet Spots]]
- [[Meter]]
- [[Taps Direccionales]]
- [[Espada]]
