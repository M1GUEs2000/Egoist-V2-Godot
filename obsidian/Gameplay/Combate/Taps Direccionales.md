---
title: Taps Direccionales
tags:
  - egoist
  - gameplay
  - sistema
  - combate
  - input
status: active
system_status: E4
hito: H1
---

# Taps Direccionales

Los taps direccionales son gestos de combate relativos al objetivo de lock-on. Un tap hacia adelante o atras abre una ventana breve; si X o Y llega dentro de esa ventana, el arma equipada puede reemplazar el ataque normal por un especial propio.

## Contrato de input

- Requieren lock-on activo (`is_locked`), ya sea sobre un enemigo o manteniendo R1 en estado `locked-on-targetless` (ver [[Lock On]]). Sin lock-on, X e Y siguen su ruta normal.
- La direccion se mide en el plano horizontal contra el vector Player -> objetivo (o contra `locked_direction` en `locked-on-targetless`): adelante se acerca a esa direccion y atras se aleja.
- El gesto debe empezar desde input de movimiento neutral. Solo se registra la primera direccion al salir de neutral; mantener o girar el stick no abre otra ventana.
- La ventana se mantiene por slot y direccion: adelante/atras para X y adelante/atras para Y son independientes.
- Pulsar X o Y dentro de la ventana la consume una vez. El especial entra como ataque normal y no espera el release. Por defecto no gasta meter; cada arma puede documentar una variante opcional de ese gesto que cobre meter, como la Espada con `meter_button` (RT) + X. Ese boton es el mismo que carga el sprint: significa "gasto meter", no "corro" (ver [[Meter]] > El meter button).
- En los taps X e Y, mantener el boton despues del press alimenta la carga normal. El tap sale de inmediato, pero el cargado queda retenido hasta que finalice el gesto: en X, su coreografia, Mover y efectos diferidos (`directional_special_is_active`); en Y, la cadena que arranco el especial (misma rutina, `is_chain_playing`). No puede cancelar el movimiento a mitad.
- Un valor de ventana `0` desactiva ese gesto para el arma.
- **Agarrado del Brazo no hay gestos ni cargados** (filo/shimmy, cuerda, punto, tubo: `PlayerArmGrab.is_grabbing()`). X e Y salen solo como tap —pegarle al bloque del que colgas—; una carga que venia del suelo se descarta al agarrarte.

## Flujo tecnico

`PlayerCombat._track_lock_direction_tap()` corre al procesar input y por frame. Lee el input de locomocion, arma el tap desde neutral y guarda el vencimiento de cada direccion. Al presionar ataque, intenta el especial antes de llamar al `InputBuffer` normal:

```text
neutral -> direccion hacia/contra target -> ventana abierta
ventana + X/Y -> hook del WeaponBase -> especial o tap normal
```

Las armas usan hooks opcionales de `WeaponBase`; las que no los sobreescriben devuelven `false` y no cambian su comportamiento:

| Slot | Adelante | Atras |
|---|---|---|
| Y | `try_lock_forward_y_push()` | `try_lock_back_y_launcher()` |
| X | `try_lock_forward_x_static_spin()` | `try_lock_back_x_retreat()` |

Cada hook tiene su getter de ventana. La implementacion generica vive en `player/player_combat.gd`; la personalidad del movimiento vive en el arma y su tuning.

## Ejemplo: Espada

`SwordTuning` define una ventana por gesto. La Espada las usa asi:

| Gesto | Suelo | Aire |
|---|---|---|
| Tap adelante + X | Vueltas puras, sin onda. RT usa mas vueltas. | Vueltas sin onda. RT usa Floaters propios de Player/Enemy, separados de la variante normal. |
| Tap atras + X | Retroceso; RT suelta la **onda de corte** a mitad del swing y define su launcher terrestre. | Normal: retroceso corto sin onda. RT: retroceso largo, Floaters propios y onda con launcher aereo independiente. |
| Tap adelante + Y | Vuelta final que avanza al Player con `tap_forward_y_player_mover`, sin push. | Golpe de push horizontal con Floater parcial (el ex Y neutro aereo); RT: Corte Dash. |
| Tap atras + Y | Launcher sin barra que mueve solo al Enemy con `tap_back_y_enemy_mover`. | No existe: cae al Y neutro aereo, que es el plunge. |

Los knobs son `tap_forward_x_window`, `tap_back_x_window`, `tap_forward_y_window` y `tap_back_y_window`. Cada gesto lleva sus propios perfiles de desplazamiento y hang, separados de los del resto de los golpes; la lista completa esta en [[Espada]] y la primitiva en [[Mover y Floater]].

## Como agregar un gesto a un arma

1. Agregar el campo de ventana al `WeaponTuning` especifico del arma y dejarlo en `0` si debe permanecer apagado por defecto. Va en su propio grupo del gesto, con los perfiles del golpe en subgrupos por tramo; la convencion esta en [[Armas]].
2. Sobrescribir el getter y el hook adecuado en la clase del arma. El hook debe devolver `true` solo si inicio la rutina especial.
3. Iniciar el movimiento, hitboxes y efectos desde la rutina del arma. `PlayerCombat` no decide coreografia.
4. Probar sin lock-on, con stick sostenido, cambiando rapidamente de direccion y venciendo la ventana: todos deben caer al ataque normal.

## Relacionado

- [[Combate]]
- [[Input Feel]]
- [[Espada]]
- [[Mover y Floater]]
- [[Lock On]]
