---
title: VFX
tags:
  - egoist
  - gameplay
  - vfx
  - sistema
status: active
system_status: E2
hito: H1
---

# VFX

Capa de efectos visuales del combate y las habilidades: lo que se ve cuando algo pasa. Vive en
`visual/`. Es una capa **puramente visual** — ningun VFX abre hitboxes, mueve cuerpos ni decide
impactos. Misma regla que [[Animacion]]: traduce estados ya resueltos a imagen.

> [!warning] Cero arte final antes de H3
> Lo que hay hoy es greybox y assets prestados (bundles Brackeys y Binbun en `assets/`, flares
> sueltos en `assets/textures/vfx/`, mas efectos procedurales sin textura). Ver [[Direccion de Arte]]
> para el estilo objetivo y [[Blender Pipeline]] para lo que se autora de verdad. Nada de esto es
> definitivo.

## El contrato: VfxInjector

`VfxInjector` (`visual/vfx_injector.gd`) es la unica superficie para meter un efecto en cualquier
sistema. Es **duck typing**, no una clase base: cualquier nodo que exponga `one_shot`, `play()` y
`finished` enchufa, y por eso los bundles externos funcionan sin envolverlos.

| Funcion | Que hace |
|---|---|
| `spawn_impact(scene, parent, at, ...)` | Instancia el efecto one-shot en un punto del mundo y lo auto-libera al terminar (o a los 2 s si el efecto no emite `finished`). |
| `play(vfx, loop)` | `loop = true` para un efecto permanente (el aura del brazo), `false` para one-shot. |
| `apply_look(vfx, tint, ...)` | Pinta el efecto con colores propios. Cubre las dos convenciones que conviven: `primary_color`/`secondary_color`/`emission` de los Binbun y `tint_color`/`fringe_color`/`brightness` de los flipbooks y particulas. `fringe_color` es la panza del tajo de la [[Espada]]: cumple el mismo rol que `secondary` en los Binbun, con otro nombre, y por eso lee del mismo parametro. |

Nacio duplicado dentro de `PlayerArm` (aura + impacto) y se extrajo cuando las armas necesitaron lo
mismo para el golpe.

## Quien pide efectos

Los one-shots NO se referencian por ruta desde el codigo: cada sistema los declara como `PackedScene`
en su tuning. El `SweetSpotIndicator` es la excepcion persistente: viene montado en la escena de cada
arma porque debe seguir el hueso durante toda la carga.

| Sistema | Campo | Cuando |
|---|---|---|
| Armas ([[Espada]], [[Mazo]]) | `WeaponTuning.hit_vfx_scene` · `hit_vfx_scale` · `hit_vfx_inset` | Al conectar un golpe (`WeaponBase`). |
| Armas ([[Slash Card]]) | `WeaponTuning.slash_by_clip` | Al arrancar cada swing cuyo clip tiene card: reemplaza a la estela. Una card por **animacion**, no por golpe. |
| Armas | `WeaponTuning.hit_vfx_empowered_*` | El MISMO impacto, mas grande y mas rojo, cuando el golpe vale mas (RT / cargado / sweet spot). Ver abajo. |
| Armas | `WeaponTuning.push_vfx_scene` · `push_vfx_scale` · `push_vfx_inset` | Al empujar un cuerpo. `VfxClash`, ver abajo. |
| Armas | `WeaponTuning.parry_vfx_scene` · `parry_vfx_scale` · `parry_vfx_duration_scale` | Al parriar (solo melee; el deflect de proyectil no lo usa). `VfxClash`. |
| Armas ([[Sweet Spots]]) | `sweet_spot_indicator.tscn` montado bajo `Hand/Pivot` + `WeaponTuning.sweet_spot_indicator_color` | Durante toda la carga: el aro exterior se contrae y al coincidir con el interior marca la ventana perfecta. |
| Armas ([[Sweet Spots]]) | `WeaponTuning.sweet_spot_vfx_scene` · `sweet_spot_vfx_scale` · `sweet_spot_vfx_offset` | Al soltar dentro de la ventana: `VfxSweetSpotActivate` confirma el acierto. |
| proyectil (onda de corte) | `Projectile.hit_vfx_scene` · `hit_vfx_scale` · `hit_vfx_inset` | Al atravesar un cuerpo con `pierce = true`. Cada objetivo recibe su propio impacto usando el mismo `VfxSwordImpact`; `aim` sale de `_velocity` del proyectil. Ver abajo. |
| [[Brazo]] | `ArmTuning.vfx_scene` | Aura permanente colgada de un `BoneAttachment3D`. Tambien es el impacto **si** no hay zarpazo. |
| [[Brazo]] | `ArmTuning.hit_vfx_scene` · `hit_vfx_scale` · `hit_vfx_inset` | Al conectar un golpe **a un enemigo** (`PlayerArm._spawn_impact_vfx`). El zarpazo en X, ver abajo. |
| [[Brazo]] | `ArmTuning.burst_vfx_scene` · `reach_burst_*` · `retract_snap_vfx_*` · `burst_*_color` | Estallido `VfxBrazoBurst` en el muñon: al lanzar la cuerda y al encajar el antebrazo (el de la vuelta cuelga del Player). Ver [[#VfxBrazoBurst: estallidos del Brazo]]. |
| [[Brazo]] | `ArmTuning.grab_star_vfx_scene` · `grab_star_scale` · `grab_star_brightness` | La estrella del agarre: el puño llega a un filo, punto de agarre, tubo, punto del tap u objeto (`PlayerArm._spawn_reach_vfx_at`, `PlayerArmGrab.spawn_grab_star`). |
| [[Brazo]] | `ArmTuning.ready_vfx_*` | Al marcar un [[brazo-interactuables\|interactuable]]: el MISMO `VfxSweetSpotActivate`, recoloreado a fucsia (objeto) y morado (hombro). Unico efecto que sale por `spawn_impact_recolored` — ver [[brazo-interactuables#El aviso de "desde ahora podes"\|el aviso del Brazo]]. |
| [[Ledge Grab]] | `ArmTuning.ledge_marker_*` + `grab_tether_*` | Circulo billboard procedural al adquirir el borde; durante el agarre extiende la cuerda del Brazo (`VfxTether` con `vfx_arm_rope.gdshader`: linea + trenza con dither) entre borde y muñon. |
| [[Push]] | `PushSettings.apex_vfx_*` | Estrellas fucsias sostenidas de 1.0 s (variante `vfx_brazo_link.tscn`, pose maxima desde el primer frame, sin entrada ni desvanecimiento) al entrar en slow motion del Y adelante aereo Dash sin RT: fuente escala 1.6, receptor 3.2. Activa aberracion cromatica y anuncia el Brazo-link: pulsar el Brazo durante la estrella activa la atraccion, sin exigir impacto. Sin hueso, usa offset sobre el cuerpo. |
| [[Espada]] | `SwordTuning.wait_branch_vfx_*` | Al entrar en cualquier rama de espera (tambien anidada): el mismo `VfxSweetSpotActivate` del checkpoint, recoloreado blanco con X y rojo con Y segun el tap que abre la rama. |
| [[Areas]] | `CheckpointTuning.activate_vfx_*` | Al activar un checkpoint invisible: el MISMO `VfxSweetSpotActivate`, recoloreado a azul oscuro. Confirma el nuevo respawn sin decidir gameplay. |
| [[Enemigos]] | nodo `PushSmoke` en la escena | Mientras dura el push (ver [[Humo del Push]]). No sale por `VfxInjector` ni se declara en un tuning: esta cableado en `grounded_enemy.tscn`. |
| Player | nodos `RunSmoke` y `WallSlideSmoke` en la escena | Al deslizarse en pared, y al correr por el suelo — pero **continuo solo con sprint**: sin sprint es una ráfaga de arranque (`run_dust_burst_duration`, ver [[Sprint]]). Tampoco salen por `VfxInjector`: son emisores cableados en `player.tscn`, y su look vive entero ahí (nadie los tinta en runtime). |
| Player ([[Trail de Viento Corporal]]) | nodo `BodyWindTrail` + `data/body_wind_trail_tuning.tres` | Seis cintas de viento transparente luminoso con blur gaussiano y dither Bayer ancladas a huesos del cuerpo (ritmo 4/6) al alcanzar las velocidades de landing roll, y con gradiente de brillo en los eventos de rebote/impulso (wall jump, Wall Bounce, salto del rol, dash jump, zona verde — reemplaza al viejo [[Trail de Calor]] de las manos). Tampoco sale por `VfxInjector`. |
| Player ([[Trail de Dash Verde]]) | nodo `DashTrail` (`BodyEvapTrail`) + `data/dash_trail_tuning.tres` | Seis cintas verdes + seis hebras finas continuas en los 6 huesos durante el dash terrestre y el airdash, que se separan en segmentos escalonados flotando hacia arriba (`+Y`) con enfriado de 5 paradas (`#BEFF31→#00A89F`) y dither Bayer 4×4. Reusable para sweetspot y cargados. Tampoco sale por `VfxInjector`. |
| Player ([[Afterimages]]) | nodo `Afterimages` + un `data/mesh_afterimages_*_tuning.tres` por fuente | Cinco fuentes: gesto de arma que gasta barra (magenta) + dash, doble salto, sprint y wall slide (lima de traversal). Tampoco sale por `VfxInjector`. |

## Reproductores

Todos exponen el mismo contrato, asi que son intercambiables en cualquier `vfx_scene`.

| Nodo | Que es |
|---|---|
| `FlipbookVFX` | Spritesheet en grilla sobre un quad billboard (`flipbook_vfx.gdshader`). `blend_add`, asi que el fondo negro de los sheets se vuelve transparente solo. Tuneable: textura, grilla, fps, tinte, brillo. |
| `ParticleBurstVFX` | Burst de `GPUParticles3D` con un sprite suelto. El script solo pone sprite y tinte: amount, lifetime, spread y velocidad se tunean en el inspector nativo de Godot. |
| `SmokeStylizedVFX` | Nubes 3D con volumen y shader propio, no billboards. Lo usan la estela del push y el feedback continuo del Player (correr y wall slide; ver [[Humo del Push]]). |
| [[Humo Dither]] | Columna de humo de ambiente: cards billboard opacas que se deshacen por dither Bayer al subir. Dos versiones: `vfx_smoke_dither.tscn` (particulas) y `SmokeColumn` (`vfx_smoke_column.tscn`, MultiMesh animada en shader, con LOD). No es one-shot ni sale por `VfxInjector`. |
| `VfxHitLinea` | Impacto actual de la [[Espada]] (`visual/vfx_hit_linea.tscn`, `hit_vfx_scale` 2): linea roja con chispas y destellos, autorada en Blender (`assets/vfx/HitLinea.glb`). La linea se acuesta sobre el eje que le da `aim` y su plano mira a la camara. Con una [[Slash Card]] viva se cruza **perpendicular** a ella. |
| `VfxSwordImpact` | Impacto anterior de la [[Espada]] (`visual/vfx_sword_impact.tscn`), reemplazado por `VfxHitLinea` el 2026-10-08; lo sigue usando la onda de corte: tajo recto (`vfx_slash_impact.gdshader`, SDF procedural) + flash chico + motas disparadas en la tangente. Disenado para leer CORTE; vive en el enemigo y lo apunta la hoja, ver abajo. |
| `VfxBrazoBurst` | Estallidos del [[Brazo]] autorados en Blender (`visual/vfx_brazo_burst.gd`): `vfx_brazo_salida.tscn` (lenguas + chispas + estrella) y `vfx_brazo_agarre.tscn` (solo la estrella). Mismo shader que `VfxHitLinea`; colores reemplazables por `apply_look`. Ver abajo. |
| `VfxArmImpact` | Zarpazo del [[Brazo]] (`visual/vfx_arm_impact.tscn`): el **mismo** script y el mismo shader que el tajo de la Espada, con dos capas cruzadas en X y en morado/azul. Ver abajo. |
| `VfxMaceImpact` | Impacto propio del [[Mazo]] (`visual/vfx_mace_impact.tscn`): flash con punch de escala + anillo de choque aplastado (`vfx_impact_ring.gdshader`, SDF procedural sin textura) + escombros con gravedad. Disenado para leer PESO; curvas y colores tuneables en el inspector. |
| `VfxClash` | Estallido de CHOQUE del parry y del push (`visual/vfx_clash.tscn`). Aro hueco + cruces que lo atraviesan. Unico efecto que va en **mezcla** y no en aditivo, ver abajo. |
| `VfxSweetSpotActivate` | Estallido de ACTIVACION del sweet spot (`visual/vfx_sweetspot_activate.tscn`): sale del centro del Player al soltar un cargado dentro de la ventana perfecta. Mismo script y mismo shader que `VfxClash`, con dos aros que se expanden; grande pero con las lineas MAS finas, ver abajo. |
| `VfxRadialBurst` | Corona de puas alrededor de un centro vacio + chispas (`visual/vfx_radial_burst.tscn`). Marca el ARRANQUE de una habilidad. Lo usa el doble salto (`PlayerTuning.double_jump_burst_vfx`). No billboardea: su plano lo fija el `aim`. |
| `VfxTraversalBounce` | Estallido con fragmentos con volumen (`visual/vfx_traversal_bounce.tscn`): cada cono apunta a una profundidad distinta para leerse contra una pared. Lo usa el rebote de traversal (`PlayerTuning.traversal_bounce_vfx`). |
| [[VfxSlashBurst]] | Burst radial corto que complementa al tajo del impacto. |
| [[Slash Card]] | `VfxSlashArc`: arco autorado en Blender (`SlashBasico.glb`, cuatro capas) que reemplaza a la estela en los golpes cuya animacion tiene card. Queda clavado en el aire. Variantes con la misma anatomia: circulo (`SlashCirculo.glb`, Adelante + X) y franja recta (`SlashRecto.glb`, X + Salto). |
| [[Trail]] | Estela de la hoja. **No** es one-shot ni sale por `VfxInjector`: genera su geometria en runtime y lo prenden las ventanas de dano del golpe. Su color dice si el golpe pago barra. |
| [[Blur y Rayas de la Espada]] | Blur que aclara lo de atras + rayas de tinta del color de la hoja (verde X / rosa Y) en el swing de la Espada. Lo prende la misma ventana que la [[Trail|estela]]; genera su geometria en runtime. |
| [[Afterimages]] | Siluetas congeladas del maniqui. Tampoco sale por `VfxInjector`: hornea la pose del esqueleto (`bake_mesh_from_current_skeleton_pose`) y cuelga cada ghost del mundo. Unico efecto compartido por combate y traversal, con **un perfil por fuente**; el de combate ademas escala con el sweet spot. |
| `SwordSlashWave` | Onda de corte de la [[Espada]] (`visual/vfx_sword_slash.tscn`): la media luna que sale del tap atras + X con RT. Tampoco sale por `VfxInjector` — **tiene hitbox propia**, ver abajo. |

## Aditivo o mezcla: lo decide el FONDO contra el que sale el efecto

La convencion del proyecto es `blend_add` (el negro de las texturas se vuelve transparente solo y el
brillo >1 se convierte en glow con el bloom). Vale mientras el efecto salga contra algo **oscuro**:
un enemigo, una pared, el cuerpo golpeado.

> [!warning] Contra el cielo y el suelo del mundo, el aditivo no tiene rango
> El mundo de Egoist es gris **claro** (~0.75). Sumar sobre eso solo puede ir hacia el blanco: con
> brillo alto el efecto revienta en una mancha blanca sin forma, y con brillo bajo desaparece. No hay
> punto intermedio — no es cuestion de tunear el brillo, el fondo ya se comio el rango.
>
> Un efecto que puede salir al aire libre va en **`blend_mix`**: pinta su color con la mascara como
> alpha, asi la silueta sobrevive contra cualquier fondo. **El glow no se pierde**: el
> `glow_hdr_threshold` del mundo es 1.0, asi que un color por encima de 1 sigue disparando el bloom
> aunque no se sume al fondo.

Hoy el unico en mezcla es [[#VfxClash]], que es tambien el unico que sale al aire libre en vez de
pegado a un cuerpo. Los impactos de arma nacen DENTRO del enemigo y siguen en aditivo.

La regla aplica a cada capa por separado: mezclar capas de los dos tipos en un mismo efecto deja las
aditivas reventando en blanco al lado de las otras.

## El impacto vive en el ENEMIGO, y la hoja solo lo apunta

El impacto sale en `WeaponBase._on_hit`, y ahi hay tres datos que decidir:

| Dato | De donde sale | Por que |
|---|---|---|
| Padre | El enemigo golpeado (`Hurtbox.owner_node`). | El golpe es algo que le pasa a **él**: tiene que viajar con él. Colgado del mundo en una posicion fija, un enemigo empujado o lanzado deja el efecto flotando atras. |
| Posicion | El punto de la hoja recortado dentro de la caja de sus **meshes visibles** (`_hit_vfx_bounds`) y hundido segun `hit_vfx_inset` hacia el **centro del hurtbox** (`_body_center`). La Espada usa inset 1: nace en la mitad del cuerpo. | La mesh dice donde esta el cuerpo de verdad. La capsula de fisica es un cilindro fijo y la hitbox es **generosa a proposito** —se ensancha por feel—, asi que ninguna de las dos sabe donde termina el enemigo. |
| Orientacion | `RibbonTrail.sweep_direction()`: por donde iba la punta de la hoja. Con una [[Slash Card]] viva, la **normal** de su plano: el impacto se cruza perpendicular al corte. | Es lo unico que tiene que ser exacto. Un impacto sin direccion sale de frente y deja de leer como corte. |

> [!important] El punto de la hoja se RECORTA contra la mesh
> Un golpe que conecta con el borde generoso del hurtbox tiene la hoja lejos del cuerpo; sin
> recortar, el tajo salia **al lado** del enemigo. La caja de la mesh es la que decide que es
> "encima del enemigo", y `hit_vfx_inset` (0.45) lo hunde desde la piel hacia el centro.
>
> Se une el AABB de cada `MeshInstance3D` visible: eso deja fuera el ragdoll (oculto) y los emisores
> de particulas, y sigue la pose del maniqui. Un enemigo sin ninguna mesh visible cae al centro del
> hurtbox. Un `Marker3D` llamado `HitVfxOrigin` en el enemigo pisa el centro calculado, por si algun
> enemigo raro lo necesita — hoy ninguno lo usa.

> [!warning] La caja de la mesh NO sirve de centro
> Junta todo lo visible del enemigo, incluida la `DebugSphere` del `BounceHitbox` arriba de la
> cabeza: el impacto salia corrido hacia arriba. El centro sale de la `CollisionShape3D` del hurtbox
> (`_body_center`); la caja queda solo para recortar el contacto. *(2026-10-08)*

> [!important] No hay una segunda hitbox "fina" para el VFX
> La tentacion es marcar el filo con otra Area3D para saber de donde salen los tajos. Seria una
> segunda fuente de verdad que mantener alineada —y golpes donde una conecta y la otra no, o sea
> impactos sin efecto—. La hoja **ya** publica su linea en el mundo cada frame: son los mismos dos
> markers que dibujan el arco. Es la misma razon por la que la estela no tiene mesh autorado.

`WeaponTuning.hit_vfx_blade_bias` mezcla entre las dos referencias (0 = centro del enemigo, 1 = la
hoja). Solo hace algo en un arma con estela: el [[Mazo]] no tiene, y por eso su impacto sigue
naciendo en el centro del hurtbox y sin orientar — que es lo correcto para un efecto radial.

> [!warning] La hoja manda en la ORIENTACION, no tanto en la posicion
> Pegado al filo (bias 1.0) el tajo aparece en el borde del enemigo o al lado, y lee como que salio
> donde quiso. El golpe se ve **dentro** del cuerpo golpeado: la Espada usa `0.2`. Lo que si tiene
> que ser exacto es hacia donde encara, y eso sigue saliendo entero de la hoja.
>
> Nacer dentro del enemigo obliga al tajo a ir con `depth_test_disabled`: si no, lo tapa justo el
> cuerpo que acaba de golpear y solo se ve el pedazo que sobresale de la silueta.

La tangente se mide contra **varias muestras atras** (`RibbonTrail.SWEEP_SAMPLES`), no contra la
anterior sola: ese ultimo par son milisegundos y cualquier tironcito de la animacion lo gira entero.
El golpe que conecta en el primer frame de la ventana no tiene ni dos muestras todavia, y ahi el
fallback es el frente del Player.

`VfxInjector.spawn_impact` acepta `aim` para esto: deja el **-Z** del efecto en esa direccion. El
tajo lo usa para billboardear cilindricamente alrededor de la tangente, igual que la onda de corte
alrededor de su eje de vuelo.

## El zarpazo del Brazo es el mismo tajo, en X

`VfxArmImpact` (`visual/vfx_arm_impact.tscn`) **no** es un efecto nuevo: reusa `vfx_sword_impact.gd`
y `vfx_slash_impact.gdshader` tal cual. Lo unico propio son la escena y sus valores — dos capas de
tajo en vez de una, nucleo **azul** y contorno **morado** (el color del Brazo, el mismo del aura).

El script toma como tajo a **todos** los hijos que empiecen con `Slash`, asi que sumar o sacar
brazos de la X es duplicar un nodo en la escena. Comparten vida, escala y color; lo unico que los
separa es el `roll` de su material.

> [!important] La X se hace con `roll`, no rotando el nodo
> El tajo billboardea **cilindricamente** alrededor del -Z del nodo. Rotar el `MeshInstance3D` para
> cruzar el segundo tajo le cambia ese eje: los dos se irian en profundidad y se verian de canto en
> vez de cruzarse. `roll` gira la base dentro del plano de la **pantalla**, con el eje intacto.
>
> Los dos rolls tienen que ser opuestos (hoy `±0.65 rad`). Si se emparejan, los quads quedan uno
> encima del otro: no hay error, solo un tajo unico que se ve mas brillante — que es justo lo que
> `tools/check_arm_impact_vfx.gd` vigila.

> [!warning] El `aim` del zarpazo es el LATERAL del Player, no su frente
> El Brazo pega de frente, y ese seria el eje "honesto"; pero con la camara detras el eje apuntaria
> a la camara y el billboard cilindrico se queda sin plano (cae al degenerado). Con el lateral, la X
> queda de frente. Es la unica libertad que se toma respecto al tajo de la Espada, que si tiene una
> tangente de swing de verdad.

## VfxBrazoBurst: estallidos del Brazo

Misma division que `VfxHitLinea`: **Blender pone la geometria y el timing, Godot la forma y el
color.** Las escenas `BrazoSalida` y `BrazoAgarre` de `tools/art_sources/slash_vfx_anatomy.blend` se
exportan a `assets/vfx/BrazoSalida.glb` / `BrazoAgarre.glb` (una sola animacion,
`ACTIVE_ACTIONS`). El `.import` de cada glb mapea sus materiales por nombre a
`visual/vfx_brazo_{lengua,chispa,destello}.tres`, todos sobre `vfx_hit_linea.gdshader`. Los colores
son `instance uniform` (`tint_color`, `fringe_color`, `brightness`): el mismo efecto sirve en
cualquier color, y por eso sale por `spawn_impact_recolored`.

- **De frente a la camara cada frame.** El import glTF (Z-arriba → Y-arriba) acuesta el efecto en XZ;
  `_face_camera` lo levanta con un giro fijo de 90° y le copia la basis de la camara.
- **El borrado de las lenguas** (propiedad `fade` animada en Blender) no viaja en glTF: lo reproduce el
  script con `tongue_fade_from/to` y `tongue_stagger`.
- **Radial y redondo.** Las lenguas llegan igual de lejos para los cuatro lados (~2 m a escala 1).

> [!warning] Escala 0 en Blender rompe la rotacion exportada
> Una clave de escala en **0** (el "crece desde nada") deja la matriz degenerada y el exportador glTF
> saca mal la rotacion: cada lengua llegaba girada a otro angulo y el estallido se veia aplastado. Las
> claves van a **0.001**. Ademas el empty raiz de cada escena esta inclinado para su camara de
> Blender: se exporta con su transform en identidad y se restaura despues.

`tests/test_vfx_brazo_burst.gd` vigila capas y materiales, la animacion unica, el plano XZ del glb,
que el estallido sea redondo y centrado, el color reemplazable, el shader de la cuerda y que
`ArmTuning` apunte a las dos escenas.

## SweetSpotRing: el reloj del sweet spot

Misma tuberia que `VfxBrazoBurst`, pero con **varios clips** en un glb. La escena `CirculoCierre` de
`tools/art_sources/slash_vfx_anatomy.blend` se exporta a `assets/vfx/CirculoCierre.glb` con cinco
animaciones (`Previo`, `Unido`, `UnidoRevienta`, `PulsaRevienta`, `PulsaApaga`); que significa cada
una y cuando sale esta en [[Sweet Spots]]. Reusa los materiales del Brazo (`vfx_brazo_chispa.tres` y
`vfx_brazo_destello.tres`, mapeados en el `.import`). Los arcos y el anillo cambian de forma con
**shape keys** (`Cierre`, `Onda`), que viajan como morph targets.

- En Blender cada clip es una action con un slot por pieza. `CirculoCierre_Clips` es una escena de
  previa con los cinco en grilla (copias que usan las mismas actions) y **no se exporta**.

> [!warning] Exportar varios clips: pistas NLA y sin optimizar
> - `ACTIONS` / `ACTIVE_ACTIONS` exportan **solo la action activa**. Cada pieza lleva una pista NLA
>   muteada por clip (mismo nombre en todas) y se exporta en `NLA_TRACKS` con las pistas desmuteadas
>   y sin action activa; despues se vuelven a mutear.
> - `export_optimize_animation_size` **borra los canales constantes** de cada clip, y el import de
>   Godot hace lo mismo con `remove_immutable_tracks`. Los dos van apagados: un clip tiene que fijar
>   TODAS las piezas, o hereda lo que dejo el anterior (el anillo del Unido en medio del Previo).
> - Igual que el Brazo: raiz en identidad al exportar, claves de escala en 0.001.

`tests/test_sweet_spot_ring.gd` vigila los cinco clips completos, el shader de cada pieza, que las
armas lo monten y cada transicion de la carga.

## La onda de corte es la excepcion a "ningun VFX abre hitboxes"

`SwordSlashWave` **si** hace dano: no es un efecto sobre un ataque, **es** el ataque. Es un
`Projectile` (el mismo de los enemigos) con la media luna colgada como hijo, asi que la hitbox y lo
que se ve nacen, viajan y mueren juntos — que es justo lo que la regla general busca evitar cuando
son dos cosas separadas que se pueden desincronizar.

Se declara como `PackedScene` en el tuning (`SwordTuning.tap_x_meter_projectile_scene`), igual que
el resto: quien dispara y **cuando** lo decide el paso del ataque
(`AttackStep.fires_projectile` + `projectile_at`, ver [[Espada]]).

| Pieza | Archivo | Que hace |
|---|---|---|
| Escena | `visual/vfx_sword_slash.tscn` | `Projectile` con `pierce = true` + `BoxShape3D` + los dos quads. |
| Media luna | `visual/vfx_slash_wave.gdshader` | La hoja que corta: Base (la panza) + Highlight (el filo) + erosion, todo SDF procedural. |
| Estela | `visual/vfx_slash_trail.gdshader` | La cola que deja al viajar. Quad aparte, ver abajo. |
| Remate | `Projectile.hit_vfx_scene` | El mismo `VfxSwordImpact` de la hoja: la onda **es** el corte, solo que sale volando, asi que deja la misma marca. `aim` sale de su velocidad, que hace de tangente. |

Por eso `visible_bounds()` y `clamp_to_bounds()` viven en `VfxInjector` y no en `WeaponBase`: el
golpe melee mide el contacto contra la hoja y el proyectil contra su propia posicion, pero la
referencia del cuerpo golpeado es la misma para los tres (arma, onda y [[Brazo]]).

### El proyectil y sus knobs

`Projectile` (`enemies/attacks/projectile.gd`) fue extendido para dar soporte a la onda de corte:

| Campo | Que hace | Cuando importa |
|---|---|---|
| `pierce` | Atraviesa multiples cuerpos sin morir. Se anota cada dueno en `_pierced` por `instance_id`. | Siempre que el efecto debe llegar a varios objetivos en linea (onda de corte). |
| `hit_vfx_scene` | Impacto que se instancia en CADA cuerpo atravessado. Null = sin VFX (tiro enemigo default). | La onda de corte lo pone en `VfxSwordImpact`; asi cada objetivo recibe el mismo corte al ser atravesado. |
| `hit_vfx_scale` / `hit_vfx_inset` | Escala y profundidad del impacto dentro del cuerpo golpeado. | Mismo criterio que `WeaponTuning`. |
| `hit_direction_from_trajectory` | Usa `_velocity` como direccion del golpe en vez de la linea hacia el tirador. | Onda que viene de costado; si estuviera apagado el stun saldra por "atacante" en vez de por vuelo. |
| `parryable` | arma su hurtbox parryable. Si es false el proyectil atraviesa sin poder interceptarse. | `false` en la onda de corte — el player no puede parriar su propio ataque. |
| `world_switch_on_player_hit` | Voltea mundo si pega al jugador. | Para proyectiles del enemigo que cambian zona. No usado por la onda. |
| `enemy_mover` / `enemy_pusher` | Launcher o push balistico del enemy impactado. | Proyectiles enemigos con knockback extra. |

`_spawn_hit_vfx()` en `Projectile` replica la logica de `WeaponBase` aplicada al impacto melee:
1. Obtiene bounds de meshes visibles del target via `VfxInjector.visible_bounds(host, global_position)`.
2. Clampea su posicion actual al borde del bounds (`contact`).
3. Interpola entre contact y centro con `hit_vfx_inset`.
4. Pasa `aim = _velocity.normalized()` (hace de tangente del corte).

El sistema de `pierce` mantiene un array `_pierced: Array[int]` con `instance_id` de cada **cuerpo**
ya cobrado. Se anota el CUERPO (o `owner_node` de la hurtbox), nunca la hurtbox: un mismo enemigo
entra por las dos puertas — `body_entered` por su CharacterBody y `area_entered` por su Hurtbox —
y sin esto cobraria dos veces.

#### Check headless

`tools/check_slash_projectile.gd` verifica en un solo run que:
- La escena declarada en tuning tiene `Projectile` como raiz + hitbox collision.
- `pierce = true`, `parryable = false`.
- Cada `AttackSequence` que dispara tiene EXACTAMENTE UN paso con `fires_projectile > 0` y
  `projectile_at > 0` (evita disparar con el primer frame).
- `turn_rate = 0` (la onda va recta).

### Modulos relacionados

| Archivo | Que hace |
|---|---|
| `visual/vfx_sword_slash.tscn` | Escena del proyectil: `Area3D` con script `Projectile`, `CollisionShape3D`, quad de media luna (`Wave`) + quad de estela (`Trail`). Hitbox `BoxShape3D(3.2, 1.2, 0.9)` escala 1.0. |
| `visual/vfx_slash_wave.gdshader` | Media luna SDF procedural: disco menos disco corrido (crescent). Tres capas channel-packed: Base (panza) + Highlight (filo exterior) + erosion. Billboard cilindrico alrededor de `-Z` (eje de vuelo). Knobs tuneables en `vfx_slash_wave_material.tres`. |
| `visual/vfx_slash_trail.gdshader` | Estela/tail del proyectil: cinta que se afina hacia atras (head→tail). Nucleo brillante central para indicar direccion. ShaderMaterial separada en `vfx_slash_trail_material.tres`. |
| `data/weapons/sword/sword_tuning.tres` | Declara `tap_x_meter_projectile_scene`, velocidad, dano, lifetime, offset de origen. Los pasos del gesto (`tap_back_x_ground_sequence` / `tap_back_x_air_sequence`) declaran `fires_projectile = true` y `projectile_at` en el paso del swing. |

## El tajo del impacto: VfxSwordImpact + vfx_slash_impact.gdshader

`VfxSwordImpact` (`visual/vfx_sword_impact.tscn`) es el impacto que se instancia al conectar cada
golpe melee y cada cuerpo atravesado por la onda de corte. Orquestado por `VfxInjector.spawn_impact`.

| Capa | Nodo | Shader / Material |
|---|---|---|
| Tajo(s) | Hijos cuyo nombre empieza con `Slash` (`MeshInstance3D`) | `vfx_slash_impact.gdshader`. Todos los hijos `Slash` comparten vida, color, escala; se diferencian por `roll` (mismo script, mismo shader). |
| Flash | `Flash` (`MeshInstance3D`, `StandardMaterial3D`) | Standard unshaded, alpha driven por `flash_alpha` curve sobre `duration`. |
| Motas | `Sparks` (`GPUParticles3D`) | Particulas nativas Godot, lifetime propio independiente del nucleo. |

El script controla el ciclo 0→1 con un `Tween` de `duration` segundos (default 0.16s). Al terminar:
oculta tajos y flash, espera a que `Sparks.finished` emita si aun hay particulas activas.
Solo entonces emite `finished` (señal que `VfxInjector` conecta a `queue_free`).

### vfx_slash_impact.gdshader

SDF procedural de forma perfilada, **no viaja**: nace, se abre y muere en el sitio. Corre todo
sobre `progress` (0→1), movido por el script con Tween. Los knobs son tuneables en el `.tres` del
proyecto, no horneados.

**Capas (channel packing de FORMA):**

| Canal | Funcion | Significado visual |
|---|---|---|
| Base | Contorno del tajo | Borde tomate, la "brasa" que enmarca el corte. |
| Highlight | Nucleo amarillo | Centro brillante, el metal caliente. Se mide en fraccion del grosor LOCAL (`core_width`), asi se afina solo hacia las puntas junto con el tajo. |
| Support | Erosion | Ruido que crece con `progress` y se come el tajo progresivamente. |

**Orientacion:** billboard **cilindrico** alrededor del `-Z` del modelo. Ese eje es la **tangente del
swing** (por donde iba la punta de la hoja al conectar). El nodo llega ya orientado con `look_at`:
es quien spawnea (`VfxInjector.spawn_impact` pasa `aim`) o sale de la velocidad del proyectil
(`Projectile._spawn_hit_vfx`).

**Forma — Perfil, no recorte:**

```
half_thickness = belly * pow(1.0 - along^2, taper)
```

`belly * (1 - (y/span)²)^taper`: gordo al centro, cero exacto en ±span. El exponente decide cuanto
se demora en afilar (0.5 = elipse de lente; mas alto = agujas). Nunca se sale del quad. A diferencia
de la media luna (disco menos disco) que era un arco, esto es recto porque es una lente que se cierra
en las puntas sin arcos.

**Parámetros clave:**

| Parametro | Default | Que hace |
|---|---|---|
| `slash_span` | 0.98 | Medio LARGO del tajo en UV. |
| `slash_belly` | 0.5 | Medio GROSOR al centro. Knob principal de ancho. |
| `slash_taper` | 1.6 | Cuanto AFILA hacia lados. Mas alto = caida brusca en puntas. |
| `bow` | 0.0 | Curvatura parabola sobre el largo. 0 = RECTO. |
| `roll` | 0.0 | Giro del tajo DENTRO del plano de pantalla (rad). Para cruzar dos tajos en X (Brazo). |
| `edge_softness` | 0.045 | Suavidad del contorno. |
| `core_width` | 0.18 | Donde ARRANCA el nucleo amarillo, fraccion del grosor local. |
| `core_length` | 0.66 | Cuanto del LARGO cubre el nucleo. < 1 = lente adentro del cuerpo. |
| `highlight_gain` | 3.2 | Multiplicador extra sobre el color mezclado. Sube temperatura del centro. |
| `tint` | `(1.0, 0.86, 0.28, 1.0)` | Nucleo amarillo (aplicado por `apply_look`). |
| `fringe_tint` | `(1.0, 0.38, 0.12, 1.0)` | Contorno tomate. |
| `brightness` | 2.6 | Multiplicador general, empuja bloom. |
| `alpha_curve` | white | Alpha sobre progress. White = no se apaga (util para mirarlo quieto). |
| `thickness_curve` | white | Grosor sobre progress. White = thickness constante. |

**Erosion:** mismo patron que la media luna y sword_trail — ruido FBM que se come el tajo conforme
sube `progress`. El umbral es `threshold = progress * erosion_strength`. Scroll hacia atras para que
parezca que la brasa se desintegra. La escala baja (1.4) evita picarlo en puntitos.

**Render mode:** `blend_add, cull_disabled, unshaded, shadows_disabled, depth_draw_never,
depth_test_disabled`. Las dos ultimas son criticas: nace **dentro** del cuerpo golpeado y si tuviera
depth test lo taparia justo el enemigo que acaba de recibir el golpe.

**Key del script — `_grab_materials()`:** toma TODOS los hijos con nombre empezando `Slash` como
capas de tajo independientes. Cada una puede tener su `ShaderMaterial` propio (distinto `roll`).
Esto permite que `VfxArmImpact` tenga dos tajos cruzados sin tocar el script ni el shader.

> [!important] El tajo se colorea de ADENTRO hacia afuera
> Contorno **tomate**, nucleo **amarillo** y mas brillante. La primera version lo pintaba de un borde
> al otro (filo amarillo adelante, panza apagada atras) y eso lee como una **hoja**, no como una
> herida: parecia que se veia el metal, no el corte.
>
> El nucleo se mide en fracciones del GROSOR LOCAL (`core_width`), no en UV: asi se afina solo donde
> el tajo se afina y siempre queda orillado de tomate, muevas el `belly` que muevas. `core_length` lo
> cierra en lente antes de las puntas para que el amarillo no sea una espina de punta a punta.

### El golpe potenciado se ve mas caro

Un golpe que costo barra, que salio con RT o que acerto el sweet spot ya pega mas y empuja mas, pero
se veia **identico** a un tap suelto: el unico feedback de haber gastado el recurso era el numero del
daño. `WeaponBase._spawn_hit_vfx` le da el escalon visual — el mismo tajo, mas grande y mas rojo.

| Knob | Default | Que hace |
|---|---|---|
| `hit_vfx_empowered_enabled` | `true` | Apaga el escalon: todos los impactos salen iguales. |
| `hit_vfx_empowered_length` | 1.6 | Estira SOLO el largo del tajo. Ver abajo. |
| `hit_vfx_empowered_tint` | `(1.0, 0.42, 0.13)` | Nucleo del tajo (el filo). Rojo, contra el amarillo normal. |
| `hit_vfx_empowered_fringe` | `(1.0, 0.11, 0.06)` | Panza del tajo. Mas roja todavia que el nucleo. |
| `hit_vfx_empowered_brightness` | 1.35 | **ABSOLUTO**: pisa el `brightness` de la escena. |

> [!important] Es el MISMO trio que decide el daño
> El gate es `is_empowered_hit()` —cargado, RT y sweet spot—, el mismo que ya escala el golpe y
> sacude mas fuerte el push. No hay una regla nueva que aprender: si el golpe vale mas, se ve mas.
> Por eso tampoco lleva escenas separadas: es la misma lectura (un corte), mas caliente y mas grande.
> Dos escenas obligarian a tunear el tajo dos veces y se desincronizarian al primer cambio de forma.

> [!important] Se alarga, NO se agranda
> El primer intento multiplicaba la escala del efecto, y la escala es **uniforme**: engordaba el
> grosor del filo junto con el largo, asi que el golpe caro se leia como una **mancha** en vez de
> como un corte mas fuerte. *(2026-08-12)*
>
> La forma correcta es estirar solo el eje del largo. En el tajo ese eje es `slash_width` —la Y del
> nodo escala `across`, y `p.y` es el largo del tajo (ver `vfx_slash_impact.gdshader`)—, asi que el
> grosor, que lo pone la X, queda intacto. Viaja por `length_scale` de `spawn_impact`, al lado de
> `duration_scale` y por el mismo motivo: ajustar una propiedad del efecto sin tocar la escena
> compartida. Un impacto sin tajo (el [[Mazo]]) no tiene la propiedad y solo cambia de color.
>
> `tools/check_sword_impact_vfx.gd` verifica las dos mitades: que el tajo se alargue **y** que la
> escala del nodo quede en 1 — si alguien vuelve a la escala uniforme, el grosor delata el atajo.

> [!warning] El brillo potenciado no multiplica, PISA
> `hit_vfx_empowered_brightness` es absoluto porque `apply_look` escribe el valor final. Hoy calza
> con el `brightness = 1.0` de la escena, pero si se sube el de la escena y no este, **el golpe caro
> va a quemar menos que el normal**. Es el unico de los cinco knobs que se puede desincronizar solo.

> [!note] La panza viajaba sin pintar
> `apply_look` tintaba `tint_color` (el filo) pero no la panza, que en el tajo se llama
> `fringe_color` y no `secondary_color`. Con solo el filo rojo el impacto salia a dos temperaturas.
> Se resolvio leyendo la panza del parametro `secondary` que ya existia para los Binbun —es el mismo
> rol con otro nombre— en vez de agregar uno nuevo. Un efecto sin panza (el [[Mazo]]) no tiene la
> propiedad y no se entera. Lo cubre `tools/check_sword_impact_vfx.gd`, que tinta de verdad y lee lo
> que quedo: es duck typing, asi que un rename futuro no fallaria en voz alta.

> [!important] La media luna es un disco MENOS otro disco
> No es una banda de grosor constante: eso es una **"C"**, igual de gorda en las puntas que en el
> medio. Restando dos discos corridos salen la panza al centro y las dos puntas afiladas **solas**,
> sin recortar nada a mano. Es la diferencia entre que lea como corte o como aro.

> [!note] La estela va en un quad aparte, no en el mismo shader
> Rompe la preferencia de fusionar capas por channel packing, y a proposito: la forma de la media
> luna esta atada a las proporciones de SU quad (`arc_center`/`arc_radius` son UV normalizado), asi
> que alargarlo para que entrara la cola habria deformado el arco ya aprobado. Cuesta un draw call.

Los dos quads billboardean **cilindricamente** alrededor del eje de vuelo: ruedan hasta encarar la
camara pero el eje no se mueve. Un billboard libre pondria la onda de frente incluso viajando hacia
la camara, y una onda de corte tiene que conservar su direccion. El eje sale del propio modelo
(`Projectile` hace `look_at(velocidad)`, o sea su `-Z` ES el vuelo): nadie lo pasa por parametro.

`pierce` existe por la forma: una media luna ancha promete varios objetivos, y un proyectil que
muere en el primero desmiente lo que se ve. Atraviesa **cuerpos**, no paredes.

## VfxClash

El choque del parry y del push. `VfxClash` (`visual/vfx_clash.tscn` + `vfx_clash.gd` +
`vfx_clash_layer.gdshader`) es el efecto compartido de los dos eventos. Los dos dicen lo mismo — una fuerza se freno en seco contra algo y se
descargo desde el punto de contacto — asi que comparten escena y se separan por color y escala desde
el tuning del arma. No es un corte (eso es `VfxSwordImpact`) ni un aplaste (`VfxMaceImpact`).

Las capas son **todas el mismo shader** sobre un quad billboard; lo unico que las separa es su
textura, sus curvas y su color:

| Capa | Rol | Que es |
|---|---|---|
| `LayerRing` | Base | El aro del choque. SDF procedural, sin textura (`ring_mode`). |
| `LayerStar` | Highlight | La cruz larga que atraviesa el aro. Vende el frame del contacto. |
| `LayerStarMinor` | Support | La misma cruz girada 30° y mas chica: entre las dos dan ocho puntas de largos distintos. |

El script toma como capa a **cualquier hijo `Layer*`** con `ShaderMaterial` — mismo patron que los
`Slash*` de `VfxSwordImpact` —, asi que sumar o sacar una capa es tocar la escena y nada mas. Solo
corre `progress` 0→1 sobre `duration` y reparte el reloj; la forma de cada capa vive en sus curvas.

> [!important] El centro va HUECO
> Los flares saturan en su centro, y con varias cruces apiladas el medio se vuelve una bola blanca
> que se come el aro. Dos uniforms lo evitan y son los que separan "impacto" de "pelota de luz":
> `hollow` abre un agujero en la forma, y `contrast` eleva la mascara a una potencia para matar los
> grises bajos —el halo difuso que traen los flares alrededor de las puntas—. Subir `contrast`
> tambien acorta las puntas (les come la cola), asi que se compensa agrandando el quad.

> [!warning] No lleva particulas
> Tuvo un emisor de motas y se saco: era la unica capa en aditivo, asi que contra el gris claro
> reventaba a blanco y tapaba el aro. Si vuelven, tienen que ir en mezcla como el resto.

> [!important] El detalle fino pone un piso a la escala
> El aro tiene `0.03` de grosor sobre un quad de 1.6. Por debajo de `~0.9` de escala el aro y las
> puntas caen debajo del pixel: dejan de dibujarse y lo unico que queda es el centro, o sea una bola
> sin forma. `tools/check_clash_vfx.gd` lo vigila porque no falla en voz alta — el efecto "funciona",
> solo que no se puede leer.

### Donde nace cada uno

Es lo que distingue a los dos eventos, y cada uno mide contra una referencia distinta:

| | Punto | Anclaje |
|---|---|---|
| **Parry** | Punto medio entre las dos hitboxes de arma: la propia y la del enemigo (`EnemyBase.parry_weapon_point`, que `MeleeAttack` captura ANTES de resetear su mano — el ultimo instante en que la posicion refleja el choque). | El **mundo**. Un parry es un choque en un punto del espacio y las dos armas rebotan desde ahi; colgado del enemigo, el destello se iria con el mientras retrocede por el stun. |
| **Push** | El contacto de la hoja recortado contra la mesh, hundido segun `push_vfx_inset` (**0** = sobre la piel). | El **mundo**. El cuerpo sale disparado y el estallido no lo acompaña: eso es lo que hace leer el desplazamiento. |

> [!important] El push tiene su propio inset, separado del impacto
> Los dos efectos quieren cosas opuestas: el impacto se hunde (`hit_vfx_inset`) para leer como un
> golpe DENTRO del cuerpo, y el push tiene que quedarse en el contacto — es la puerta por la que el
> enemigo sale. Con un solo inset compartido, subir el del impacto mandaba el estallido del push al
> centro del enemigo.

### Color

`tint_color` y `core_tint` **multiplican** el color propio de cada capa en vez de pisarlo, asi que
recolorean el efecto entero conservando las relaciones entre capas. `brightness` moderado (1.6): en
mezcla ya no suma al fondo, pero pasarse devuelve la mancha blanca.

## SweetSpotIndicator: reloj alrededor del arma

`visual/sweet_spot_indicator.tscn` es el feedback completo de [[Sweet Spots]]. Dos quads billboard
usan `sweet_spot_indicator.gdshader`: un SDF dibuja un aro interior fijo y otro exterior que se
contrae desde el press. `PlayerCombat` le pasa `InputBuffer.held_duration()`, el mismo valor que
despues resuelve `WeaponTuning.in_sweet_spot`, así que imagen y gameplay no mantienen relojes
paralelos.

| Capa | Rol |
|---|---|
| InnerRing | Base: objetivo estable y tamaño final. |
| OuterRing | Highlight: cuenta regresiva que se contrae hasta coincidir. |
| Coincidencia | Ventana activa: ambos aclaran el color y pulsan durante `sweet_spot_duration`. |
| Paso de largo | Fallo: el exterior cruza hacia dentro y los dos se desvanecen. |

No lleva texturas, emisión sobre la mesh del arma ni motas. Son dos draw calls transparentes
localizados, sin samplers ni luces. Va en `blend_mix` porque el mundo claro se comería una línea
aditiva. El nodo está en `hand_attachment_payload`, por lo que acompaña al arma visible en la
animación y no se queda orbitando el Player. Permanece oculto hasta superar `reveal_delay = 0.15 s`,
así que los taps no lo muestran.

La forma y el feel se tunean en la escena (`inner_radius`, `outer_radius`, `ring_thickness`, brillos,
pulso y `miss_fade_duration`); la firma cromática por arma vive en
`WeaponTuning.sweet_spot_indicator_color`. `tools/check_sweet_spot_indicator.gd` vigila las dos
capas, el montaje en Espada/Mazo, el anclaje a mano y que se use el tiempo real del buffer.

## VfxSweetSpotActivate: estallido radial compartido

`visual/vfx_sweetspot_activate.tscn` vuelve a confirmar el acierto de las armas al soltar dentro de
la ventana, además de seguir reutilizado por checkpoints, interactuables del [[Brazo]] y traversal.
Reusa `vfx_clash.gd` y `vfx_clash_layer.gdshader`; sus dos aros expansivos y cruces siguen vigilados
por `tools/check_clash_vfx.gd`.

## Frontera: que NO es VFX

Los shaders que pintan el MUNDO tienen dueño propio y no viven en este nodo, aunque compartan
carpeta:

- `world_burn.gdshader` → [[World Switch]] (el filo encendido del barrido; su cascara wireframe se saco)
- `other_world_shell.gdshader` → [[Colores de mundo]]
- `camera_occlusion_fade.gd` → [[Occlusion Fade de Camara]]
- El reloj de aros del sweet spot vive en `WeaponBase` + `SweetSpotIndicator` → [[Combate]], [[Sweet Spots]]

## Verificacion

Estado **E3**: el contrato funciona y tiene knobs; el nuevo reloj de Sweet Spot necesita aprobacion
de feel jugando antes de volver a E4.

## Pendiente H1

- Aprobar jugando el escalon del golpe potenciado (ver arriba): que el rojo se distinga del amarillo
  normal a la escala real del juego, y que el 1.45 no tape al enemigo golpeado.
- Aprobar jugando los dos impactos: `VfxMaceImpact` (PESO) y `VfxSwordImpact` (CORTE). Arte final
  para H3: blob del flash con caracter romo y ruido de grietas del anillo en el Mazo; el tajo de la
  Espada es SDF puro y aguanta H3 sin textura, pero sus motas piden un sprite propio.
- Aprobar jugando [[#SweetSpotIndicator: reloj alrededor del arma|SweetSpotIndicator]]: que el aro
  exterior envuelva el arma, que la coincidencia se lea como "solta ahora" y que 0.15 s de la Espada
  no se sientan demasiado breves. Primeros knobs: radios, `active_brightness`, pulso y
  `miss_fade_duration` en la escena.
- Aprobar jugando [[#VfxClash]] en sus dos eventos, que piden lecturas distintas con la misma escena:
  el parry es un choque que frena y el push es algo que sale disparado. Si no alcanza con separarlos
  por escala y `parry_vfx_duration_scale`, el siguiente paso es color propio por evento.
- Revisar el resto de los efectos contra fondo CLARO, no solo contra el enemigo: el aditivo que se ve
  bien sobre un cuerpo oscuro puede reventar en blanco al aire libre (ver la seccion de blending).
  `VfxClash` ya paso a mezcla; los demas estan sin revisar.
- El amarillo→tomate del tajo convive con el azul/rojo de la [[Trail|estela]] y el rojo del reloj de
  carga: verificar que cada etapa siga separada a la escala real del juego.
- Re-ubicar el feedback de stun y poise-chip: pintaba la capsula del player, que quedo invisible al
  entrar el maniqui UAL (ver [[Player]]).
- Tunear la estela jugando (ver [[Trail]]).
- Aprobar jugando las [[Afterimages]] en sus cinco fuentes: nunca se vieron en movimiento. En
  combate, si tapan la lectura del propio golpe que las dispara (mismo riesgo que
  `VfxSweetSpotActivate`); en traversal, si el sprint se pisa con su propia cinta y si el wall slide
  apila siluetas encima de si mismas.
- La onda de corte **desaparece de golpe** al vencer su `lifetime`: no tiene fade de salida.
- Integrar `VfxSlashBurst` como complemento del impacto: ver [[VfxSlashBurst]] para el estado del nodo.
- Decidir si la onda de corte necesita un fade-out visual antes de que `Projectile.queue_free()` la
  elimine instantaneamente (se ve como "corte al cubo" al desaparecer).

## Relacionado

- [[Trail]]
- [[Trail de Calor]]
- [[Trail de Viento Corporal]]
- [[Trail de Dash Verde]]
- [[Afterimages]]
- [[Humo del Push]]
- [[Humo Dither]]
- [[Animacion]]
- [[Combate]]
- [[Direccion de Arte]]
- [[Brazo]]
