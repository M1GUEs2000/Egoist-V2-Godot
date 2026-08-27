---
title: Sweet Spots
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
| `sweet_spot_meter_discount` | Descuento del coste de meter del cargado valido. |
| `sweet_spot_particles_*` | Aura sobre la hoja que anuncia visualmente la ventana. |
| `sweet_spot_vfx_*` | Estallido que confirma la ventana acertada (escena, escala y offset). |

Mientras se carga, `PlayerCombat` muestra el aura solo cuando la ventana esta abierta. Al disparar el hold, lee la duracion real sostenida, llama `weapon.arm_sweet_spot(...)` y luego inicia el cargado. Un cargado bufferizado no gana tiempo extra por esperar su ejecucion.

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

## El feedback son dos mitades

El aura **promete** y el estallido **cumple**, y por eso comparten color:

| | Cuando | Que es |
|---|---|---|
| Aura de motas | mientras la ventana esta ABIERTA | motas en la hoja: el tell de "solta ahora" ([[VFX]] > reproductores) |
| Estallido | al SOLTAR dentro de la ventana | `VfxSweetSpotActivate`, sale del centro del Player hacia afuera |
| Siluetas mas brillantes | durante el gesto | [[Afterimages]]: cualquier gesto pago las deja, y el sweet spot las saca con mas brillo y mas contorno |

> [!important] El estallido sale al soltar, no al conectar
> Vive en `WeaponBase.arm_sweet_spot`, junto a la resolucion del flag. Lo que se premia es el timing
> y eso ya ocurrio: un sweet spot que whiffea sigue siendo un sweet spot y ya se cobro el descuento
> de meter. Atado al impacto seria un VFX de golpe mas, no la confirmacion de la ventana.
>
> Vale para cualquier arma sin escribir una linea: el estallido no depende de que el arma consuma el
> flag, asi que la Espada lo saca en su Y cargado —que todavia no tiene efecto de sweet spot— igual
> que en su X.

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
