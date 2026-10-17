---
title: Sweet Spots
tags:
  - egoist
  - gameplay
  - sistema
  - combate
  - input
status: active
system_status: E2
hito: H1
---

# Sweet Spots

Un Sweet Spot es una ventana de timing dentro de una carga. Soltar el ataque cargado dentro de esa ventana arma el flag `WeaponBase.sweet_spot`; cada arma decide si ese flag cambia su coste, trayectoria o efecto. No es un nivel de carga: seguir sosteniendo puede dejar pasar la ventana.

## Regla y tuning

`WeaponTuning.in_sweet_spot(held)` acepta el intervalo cerrado:

```text
[sweet_spot_start, sweet_spot_start + sweet_spot_duration]
```

Ambos valores se cuentan desde el press, no desde el `hold_threshold`. `sweet_spot_duration <= 0` desactiva el sistema para esa arma.

| Knob | Funcion |
|---|---|
| `sweet_spot_start` | Segundo desde el press en que abre la ventana. |
| `sweet_spot_duration` | Duracion de la ventana. |
| `sweet_spot_freeze_duration` | Pausa total (Player incluido, salvo el reloj) al acertar; 0.4 s. 0 = sin pausa. |
| `sweet_spot_release_at` | Fraccion de esa pausa en que se suelta el Player y sale el cargado; 0.9. |
| `sweet_spot_fov_rise` | Pulso al acertar (dura de la pausa al final del cargado): % de esa duracion en que el FOV se abre; 30. |
| `sweet_spot_fov_fall` | % en que vuelve a la normalidad, justo despues; 70. Si rise + fall < 100 el FOV ya volvio antes del final del golpe. |
| `sweet_spot_aberration_rise` / `_fall` | Lo mismo para la aberracion cromatica; 10 / 90. |
| `sweet_spot_pulse_falloff` | Curva exponencial de las vueltas: mas alto = cae de golpe y se asienta lento; 5. |
| `sweet_spot_fov_boost` | Apertura del FOV en el pico, % del FOV actual; 50. 0 = sin FOV. |
| `sweet_spot_aberration_amount` | Aberracion cromatica en el pico (la camara lenta usa 0.012); 0.02. 0 = sin aberracion. |
| `sweet_spot_meter_discount` | Descuento del coste de meter del cargado valido. |
| `sweet_spot_indicator_color` | Color del nucleo del reloj y del preview del meter. |

Mientras se carga, `PlayerCombat` pasa la duracion real sostenida al reloj (`SweetSpotRing`). Al
disparar el hold, usa esa misma duracion para llamar `weapon.arm_sweet_spot(...)` —que le dice al
reloj si se acerto— y luego inicia el cargado. Un cargado bufferizado no gana tiempo extra por
esperar su ejecucion.

Al acertar la ventana, `WeaponBase` pide a `GameManager.freeze_world()` una pausa global de
`sweet_spot_freeze_duration` (0.4 s). Se congela **todo, Player incluido**: solo siguen procesando
el reloj y la salida de camara (`CameraRig` + `PixelArtViewport`, para que el efecto se siga
dibujando). `arm_sweet_spot` devuelve esa pausa y `PlayerCombat._fire_hold` espera
`sweet_spot_release_at` (90%) de ella: ahi `GameManager.exempt_from_world_freeze` suelta al Player y
sale el cargado, con el resto del mundo quieto lo que falta. El nivel de carga se lee antes de la
pausa. Si en el medio llega otro press, el cargado viejo se descarta.

Junto con la pausa sale un pulso de golpe (`GameManager.punch_pulse`, en tiempo real, asi que el
freeze no lo frena). Dura desde que arranca la pausa hasta que termina el golpe: la parte de la
pausa que el Player espera (`freeze_duration * release_at`) + `WeaponBase.charged_duration(slot)`,
que cada arma predice con la misma eleccion de secuencia que hace al salir (la Espada usa
`automatic_sequence_duration`; un arma que no la implementa devuelve 0 y el pulso dura solo la
pausa —hoy el Mazo—). Sobre ese total corren dos curvas con el mismo reloj: el FOV de `CameraRig`
(se multiplica encima del FOV del sprint) sube en el `fov_rise` % y vuelve en el `fov_fall` %
siguiente, y la aberracion cromatica de `PunchPulseFilter` (mismo shader y montaje que
`SlowMotionFilter`, material propio) hace lo mismo con los suyos. Las vueltas son exponenciales. Antes probamos
una onda de negativo y un impact frame a dos tintas; los dos quedan en git.

Fallar la ventana no pausa nada: el cargado sale en el acto, como siempre. Al terminar se restaura el
`process_mode` original de cada excepcion; una pausa de menu o cambio de estado nunca queda deshecha
por este freeze. `sweet_spot_freeze_duration = 0` desactiva la pausa.

> [!warning] El flag se apaga en el press, no solo en el hold
> `sweet_spot` solo lo ESCRIBIA `arm_sweet_spot`, que corre unicamente al soltar un cargado — nada lo
> apagaba. Un sweet spot acertado se quedaba prendido y convertia en **potenciados a todos los golpes
> siguientes**: mas push, y cada tap puntuando en el escalon `SWEET_SPOT` del [[Meter Boost]], que es
> el mas alto que hay. Se descubrio recien cuando el VFX de golpe potenciado lo hizo visible, porque
> hasta entonces el sintoma era numerico. *(2026-08-12)*
>
> Ahora `PlayerCombat` llama `weapon.clear_sweet_spot()` al arrancar cualquier gesto, en el mismo
> punto donde ya devuelve `_attack_kind` a NORMAL: son la misma baseline. **No** puede ir en
> `_on_routine_begin` junto a `_swing_paid_meter`, que es donde uno lo buscaria — `arm_sweet_spot`
> corre ANTES de la rutina del cargado (el arma necesita el flag para cobrar el meter con descuento)
> y los gestos abren otra rutina en el medio con `cancel_routines()`, asi que el reset se comeria el
> flag recien armado. Lo vigila `tools/check_sweet_spot_reset.gd`, que exige el reset debajo de cada
> baseline: un camino de gesto nuevo queda cubierto solo.

## El feedback es un reloj espacial

`visual/sweet_spot_ring.tscn` (`SweetSpotRing`) es el reloj de las armas. Vive bajo `Hand/Pivot` en
cada arma y `PlayerAnimationController` lo mueve al hueso junto con la mesh visible. Es un VFX de
Blender con cinco clips, uno por momento de la carga (ver [[VFX]] > SweetSpotRing):

| Momento | Clip | Lectura |
|---|---|---|
| Cargando, antes de `sweet_spot_start` | `Previo` | Dos arcos del circulo grande giran y se cierran hacia el chico. |
| Desde `sweet_spot_start`, mientras sostengas | `Unido` | El circulo se completa, estalla y la estrella queda girando: **solta ahora**. Pasarse de la ventana sosteniendo **no** revienta: la estrella sigue girando en loop hasta que sueltes. |
| Soltar dentro de la ventana | `UnidoRevienta` | Revienta unido (1 s): lenguas a destiempo y de largos distintos, y un campo de 14 estrellas que aparecen girando una por frame y colapsan por tandas soltando chispitas. Confirma el acierto (es la unica confirmacion; ya no sale otro estallido). |
| Soltar antes o despues de la ventana | `PulsaApaga` | Fallaste: la estrella late y se apaga suave. El que explota es solo el acierto; `PulsaRevienta` queda en el glb sin usar. |
| La carga se corta sin cargado | `PulsaApaga` | La estrella late y se apaga (tap, gesto que reemplaza al press, interrupcion). |

> [!important] El Previo no se reproduce: se posiciona
> Su cabezal sale del tiempo sostenido entre `reveal_delay` y `sweet_spot_start`, asi que el circulo
> se cierra **exactamente** cuando abre la ventana, sea cual sea el `sweet_spot_start` del arma y
> aunque haya camara lenta. Los demas clips avanzan con el delta del Player.

- Antes de `reveal_delay = 0.15` no se dibuja nada, para que un tap no muestre el reloj.
- El cancelado espera `release_grace = 0.2 s` antes de decidirse: un cargado que queda unos frames en
  el buffer al soltar mid-swing todavia llega a tiempo de resolverse como acierto o fallo.
- El loop del `Unido` repite desde `window_loop_from = 0.5 s`: ahi ya se apagaron chispas y onda, y la
  estrella (4 puntas, 12°/frame) esta a -180°, multiplo de 90° del -360° final, asi que no salta. Si
  se re-anima el `Unido` en Blender, ese punto tiene que seguir cumpliendo las dos cosas.
- El reloj viaja con la mano, salvo el `UnidoRevienta`: ese queda en el mundo donde revento
  (`top_level`) para no seguir al Player cuando sale con el cargado; el press siguiente lo vuelve a
  colgar del arma en su lugar.
- Un press que ya tuvo su final no reabre el reloj aunque el boton siga apretado; lo reabre el
  press siguiente.
- El nucleo usa `sweet_spot_indicator_color` del arma; borde, calor por capa, brillo y tamaño son
  exports de la escena.

Los aros procedurales viejos (`SweetSpotIndicator`) siguen siendo el indicador de carga del
[[Brazo]] (`ArmTuning.reach_charge_indicator_scene`); las armas ya no los usan.

## Ejemplo: Espada

La Espada usa `sweet_spot_start = 0.4 s`; conserva la duracion y el descuento base de `WeaponTuning` si el `.tres` no los sobreescribe.

Su X cargado consume el flag de dos maneras:

- Paga el coste de meter escalado con `tuning.meter_cost_scale(sweet_spot)`.
- Si el dash conecta, el Sweet Spot encadena el launcher terrestre sin gastar otra barra.
- En aire y con lock-on, el dash de Sweet Spot puede orientar su trayectoria hacia el objetivo en los tres ejes; el cargado normal conserva su rumbo recto.

Actualmente `Sword._hold_y()` no lee `sweet_spot`, por lo que el Y cargado no tiene modificador de Sweet Spot implementado. Cualquier comportamiento adicional para Y sigue siendo diseno pendiente y debe añadirse de forma explicita en la rutina de la Espada.

## Como implementar un efecto

1. Definir la ventana y el feedback visual en el `WeaponTuning` del arma.
2. En la rutina `hold`, capturar `sweet_spot` antes de iniciar operaciones asincronas o gasto de meter.
3. Aplicar el efecto en la misma ruta del cargado: coste, perfil Mover/Floater, hitbox o follow-up. No recalcular el tiempo de hold dentro del arma.
4. Mantener un cargado normal funcional fuera de la ventana y con meter insuficiente.

Patron minimo:

```gdscript
func _hold_x() -> void:
    var is_sweet := sweet_spot
    var cost_scale := tuning.meter_cost_scale(is_sweet)
    if _player.meter.spend_charged(1, true, cost_scale):
        _start_charged_attack(is_sweet)
```

## Relacionado

- [[Combate]]
- [[Input Feel]]
- [[Meter]]
- [[Espada]]
