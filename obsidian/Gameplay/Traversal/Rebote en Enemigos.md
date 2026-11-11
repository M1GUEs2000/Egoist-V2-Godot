---
title: Rebote en Enemigos
tags:
  - egoist
  - gameplay
  - sistema
  - traversal
status: active
system_status: E3
hito: H1
---

# Rebote en Enemigos

Rebote manual desde enemigos: el jugador no rebota por contacto, sino al pedir salto dentro de una ventana breve tras entrar en la caja de rebote del enemigo, estando en el aire. **El stick no hace falta para activarlo**: saltar en la esfera alcanza. Al apretar queda quieto un instante (la pausa) y **sale hacia donde apunte el stick**, en cualquier direccion; con el stick suelto sale recto hacia arriba.

## Implementado en Godot

- `PlayerEnemyBounce` es nodo hijo `EnemyBounce` del player.
- `Player._on_jump()` mantiene el orden: suelo, wall jump, enemy bounce, doble salto.
- Cada `EnemyBase` crea un `BounceHitbox` (`EnemyBounceHitbox`, `Area3D`) con una **esfera**: radio `bounce_hitbox_radius` en la escena del enemigo, o derivado de su `CollisionShape3D` corporal si vale 0.
- La esfera va **centrada en la capsula del cuerpo**, no en el origen del enemigo (los pies): ahi quedaba medio enterrada y a la altura de la cabeza no se alcanzaba. Cuando el enemigo se acuesta y la capsula gira (`body_collision_follows_pose`), la esfera la sigue.
- Basta con que la capsula del jugador **toque** la esfera (solape de shapes del `Area3D`); no hace falta tener el cuerpo adentro.
- La esfera detecta solo `World.LAYER_PLAYER`; no bloquea movimiento ni participa en dano. La normal del rebote va del centro de la esfera al centro del cuerpo del jugador.
- **Enganche asistido**, el mismo del [[Wall Slide y Wall Jump|wall slide y el Wall Bounce]]: sin contacto por la esfera, si la `WallSlideBox` del player toca la **capsula** del enemigo, el salto te acerca a el (`move_and_collide` hasta tocarlo, la camara ignora el tramo) y rebota con la normal de la capsula. Se detecta antes y se acerca recien cuando el rebote paso todas sus reglas (cooldown): un salto que no rebota no te deja movido. Si lo primero que tocas no es ese enemigo, no hay rebote.
- La velocidad de contacto (`enemy_bounce_momentum_keep`) se mide con `approach_velocity`, la de **antes** del move: ni el recorte contra la capsula ni el tp asistido la tocan.
- Enemigos inactivos por mundo y enemigos muertos desactivan su caja, igual que su colision corporal.
- El wireframe de la esfera (`bounce_hitbox_debug` en la escena del enemigo) se oculta y se muestra en juego con la casilla **Esfera de rebote** del menu F2 (`EnemyBounceHitbox.debug_show`). Solo cambia el dibujo; la esfera funciona igual.

## Reglas

- Solo en el aire.
- **Sin gate de stick** (2026-11-10): saltar en el aire dentro de la esfera rebota siempre, con el stick neutro o apuntando a cualquier lado. Antes el lateral pedia el stick hacia el enemigo y con el stick neutro el salto seguia al doble salto; ahora dentro de la esfera el salto es siempre rebote. El stick solo decide hacia donde sale.
- **Direccion por stick**: la salida se decide al **vencer la pausa**, con el stick de ese instante (relativo a camara, aplanado). Cualquier direccion vale: hacia el enemigo lo pasa de largo (en el aire no hay choque fisico con enemigos), de costado lo esquiva, hacia atras rebota como antes. La rapidez horizontal es siempre la misma (`enemy_bounce_away_speed` + la llegada que conserva `momentum_keep`, recortada al techo de momentum) y la vertical tambien (`enemy_bounce_up_speed`).
- **Stick neutro al vencer la pausa = recto hacia arriba con la potencia del doble salto** (2026-11-10): sale con la parabola del doble salto a altura maxima (`jump_max_apex_height`, `jump_duration`, via `Player.jump_straight_up_like_double_jump`), no con `enemy_bounce_up_speed`, que sobre la gravedad normal quedaba muy corto. No gasta el doble salto. Sin horizontal, sin lock de input y sin push al enemigo (solo queda el stun del apretar). Con `enemy_bounce_pause = 0` el `_cancel_jump_impulse` de `_on_jump` corre despues y le corta la parabola: hoy no pasa porque la pausa es 0.15. Para rebotar hacia atras hay que tirar el stick hacia atras.
- La llegada (`approach_velocity`) se congela al apretar: durante la pausa la esfera sigue reportando contacto con el jugador ya quieto y la pisaria con cero.
- El rebote no consume doble salto y tampoco lo restaura.
- `enemy_bounce_grace` permite saltar un instante despues del contacto.
- `enemy_bounce_cooldown` bloquea rebotar del mismo enemigo dos veces seguidas, pero permite encadenar enemigos distintos.
- El stomp (`normal == Vector3.UP`, sin normal horizontal) y el lateral se activan igual; solo cambia donde sale el golpe visual. La salida la decide el stick en los dos (neutro = solo vertical, sin push ni lock). El lock de input (`enemy_bounce_lock_time`) solo existe cuando hay impulso horizontal que proteger.
- El cooldown recuerda al enemigo por `instance_id`, no por referencia: un enemigo muerto se libera (`EnemyBase._die`) mientras su cooldown sigue corriendo.
- La reaccion del enemigo es un `push` en arco (**sin daño**) via `enemy_bounce_push` (`player_tuning.tres`), en direccion opuesta a la salida del jugador (la que eligio el stick) y **solo si hubo salida horizontal** (con el stick neutro no hay push). El `push` esta sujeto al gate de poise y cancela el Mover activo del enemigo — ambas reglas viven en [[Stun]] (*El poise es el gate de TODO desplazamiento* y *Autoridad vertical*). En la practica desplaza al enemigo del plunge de la [[Espada]], que ya esta stuneado por el golpe, y lo saca del descenso que hacia a la par del jugador.
- **Pausa** (`enemy_bounce_pause`), la misma idea que la del [[Wall Slide y Wall Jump|wall jump]]: el rebote se decide **al apretar** y espera; es la ventana para elegir la direccion con el stick. Durante la pausa el jugador queda quieto en el aire (sin gravedad ni input) y el enemigo queda **pegado a el**: stuneado y sujetado con `EnemyBase.hold_in_place` (sin gravedad, knockback, Mover del plunge ni IA); al vencer salen **juntos** el impulso del jugador y el `push` del enemigo. El golpe visual y el stun salen al apretar; el `enemy_bounce_lock_time` cuenta desde el despegue. Machacar salto durante la pausa no hace nada; tocar piso, dash, agarre, stun o un wall jump la descartan y sueltan al enemigo. El push va al enemigo rebotado aunque otro enemigo pise el contacto durante la espera. En cero sale instantaneo, como antes.
- **El rebote cancela cualquier ataque en curso** (2026-11-10), como el dodge temprano: al apretar se cortan las rutinas de las armas (hoja, combo, cargados, stab), el lunge, el pusher, un dodge encolado y la pose del golpe (`Player._cancel_attack_for_bounce`, `PlayerAnimationController.cancel_attack_pose`).
- Un rebote exitoso **cancela el plunge** del jugador (el finisher X X espera X de la [[Espada]]): es su unica salida antes del piso. Durante el plunge el doble salto no sale ni se gasta.

## Tuning

`PlayerTuning`, grupo `Enemy bounce`:

| Tuning | Funcion |
|---|---|
| `enemy_bounce_up_speed` | Impulso vertical fijo de la salida con stick (con el stick neutro manda la parabola del doble salto). Encadenar no sube mas alto. |
| `enemy_bounce_away_speed` | Impulso horizontal de salida, hacia donde apunte el stick al vencer la pausa. Con el stick neutro no se usa (sale recto arriba). |
| `enemy_bounce_momentum_keep` | Fraccion de velocidad de llegada redirigida a la salida. Default 0.0. |
| `enemy_bounce_grace` | Ventana tras el contacto. |
| `enemy_bounce_cooldown` | Bloqueo contra el mismo enemigo. |
| `enemy_bounce_pause` | Pausa entre el boton y el rebote: jugador quieto, enemigo pegado a el; es la ventana para elegir la direccion con el stick, y al vencer salen los dos impulsos juntos. `0.15` en tuning. En `0` la direccion es la del stick al apretar (que apunta al enemigo: lo pasa de largo). |
| `enemy_bounce_lock_time` | Tiempo en que el impulso horizontal bloquea input de movimiento, desde el despegue. Con el stick neutro no se usa. |
| `enemy_bounce_push` | `PushSettings` de la reaccion del enemigo (knockback sin daño). Configurado en tuning. |

## Bordes conocidos

- Si el jugador queda parado sobre la cabeza de un enemigo, `is_on_floor()` gana y el salto es normal. Tambien drena momentum como suelo. Se deja asi para mantener simple la cadena de `_on_jump()` y el modelo de drenaje.
- Un enemigo con la reserva de poise intacta (armado o no) es plataforma firme: el jugador rebota igual pero el `push` no lo desplaza (ver el gate en [[Stun]]).
- El feel depende del drenaje de [[Momentum y Bump]], que sigue en E1 hasta validacion jugando.

## Estado

E3 (2026-11-10): Tutupa aprobo jugando el rebote sin gate de stick, el stick neutro = recto arriba con la potencia del doble salto y que el rebote cancele el ataque en curso. Historia: el rebote sale, cancela el plunge y empuja al enemigo stuneado. La pausa (jugador quieto y enemigo pegado a el hasta que salen los dos impulsos) fue aprobada jugando con `enemy_bounce_pause = 0.15`. Baja de E3 a E2 por el cambio a **direccion por stick** (2026-11-09): Tutupa probo jugando la salida direccional y quedo bien. Sigue en tuning de feel (gracia, cooldown, arco del `push`). 2026-11-10: se saco el gate de stick (basta saltar en la esfera); aprobado jugando.

## Relacionado

- [[Momentum y Bump]]
- [[Wall Slide y Wall Jump]]
- [[Enemigos]]
- [[Combate]]
