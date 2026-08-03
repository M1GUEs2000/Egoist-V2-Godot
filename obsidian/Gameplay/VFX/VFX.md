---
title: VFX
tags:
  - egoist
  - gameplay
  - vfx
  - sistema
status: active
system_status: E1
hito: H1
---

# VFX

Capa de efectos visuales del combate y las habilidades: lo que se ve cuando algo pasa. Vive en
`visual/`. Es una capa **puramente visual** — ningun VFX abre hitboxes, mueve cuerpos ni decide
impactos. Misma regla que [[Animacion]]: traduce estados ya resueltos a imagen.

> [!warning] Cero arte final antes de H3
> Lo que hay hoy es greybox y assets prestados (bundles Brackeys y Binbun en `assets/`, mas efectos
> procedurales sin textura). Ver [[Direccion de Arte]] para el estilo objetivo y [[Blender Pipeline]]
> para lo que se autora de verdad. Nada de esto es definitivo.

## El contrato: VfxInjector

`VfxInjector` (`visual/vfx_injector.gd`) es la unica superficie para meter un efecto en cualquier
sistema. Es **duck typing**, no una clase base: cualquier nodo que exponga `one_shot`, `play()` y
`finished` enchufa, y por eso los bundles externos funcionan sin envolverlos.

| Funcion | Que hace |
|---|---|
| `spawn_impact(scene, parent, at, ...)` | Instancia el efecto one-shot en un punto del mundo y lo auto-libera al terminar (o a los 2 s si el efecto no emite `finished`). |
| `play(vfx, loop)` | `loop = true` para un efecto permanente (el aura del brazo), `false` para one-shot. |
| `apply_look(vfx, tint, ...)` | Pinta el efecto con colores propios. Cubre las dos convenciones que conviven: `primary_color`/`secondary_color`/`emission` de los Binbun y `tint_color`/`brightness` de los flipbooks y particulas. |

Nacio duplicado dentro de `PlayerArm` (aura + impacto) y se extrajo cuando las armas necesitaron lo
mismo para el golpe.

## Quien pide efectos

Los efectos NO se referencian por ruta desde el codigo: cada sistema los declara como `PackedScene`
en su tuning, asi que cambiar un efecto es cambiar un campo en el inspector.

| Sistema | Campo | Cuando |
|---|---|---|
| Armas ([[Espada]], [[Mazo]]) | `WeaponTuning.hit_vfx_scene` · `hit_vfx_scale` | Al conectar un golpe (`WeaponBase`). |
| [[Brazo]] | `ArmTuning.vfx_scene` | Doble uso: aura permanente colgada de un `BoneAttachment3D`, y el impacto del puño. |
| [[Enemigos]] | nodo `PushSmoke` en la escena | Mientras dura el push (ver [[Humo del Push]]). No sale por `VfxInjector` ni se declara en un tuning: esta cableado en `grounded_enemy.tscn`. |
| Player | nodos `RunSmoke` y `WallSlideSmoke` en la escena | Mientras corre por el suelo o se desliza en pared. Tampoco salen por `VfxInjector`: son emisores continuos cableados en `player.tscn`. |

## Reproductores

Todos exponen el mismo contrato, asi que son intercambiables en cualquier `vfx_scene`.

| Nodo | Que es |
|---|---|
| `FlipbookVFX` | Spritesheet en grilla sobre un quad billboard (`flipbook_vfx.gdshader`). `blend_add`, asi que el fondo negro de los sheets se vuelve transparente solo. Tuneable: textura, grilla, fps, tinte, brillo. |
| `ParticleBurstVFX` | Burst de `GPUParticles3D` con un sprite suelto. El script solo pone sprite y tinte: amount, lifetime, spread y velocidad se tunean en el inspector nativo de Godot. |
| `SmokeStylizedVFX` | Nubes 3D con volumen y shader propio, no billboards. Lo usan la estela del push y el feedback continuo del Player (correr y wall slide; ver [[Humo del Push]]). |
| `VfxSwordImpact` | Impacto propio de la [[Espada]] (`visual/vfx_sword_impact.tscn`): tajo recto (`vfx_slash_impact.gdshader`, SDF procedural) + flash chico + motas disparadas en la tangente. Disenado para leer CORTE; vive en el enemigo y lo apunta la hoja, ver abajo. |
| `VfxMaceImpact` | Impacto propio del [[Mazo]] (`visual/vfx_mace_impact.tscn`): flash con punch de escala + anillo de choque aplastado (`vfx_impact_ring.gdshader`, SDF procedural sin textura) + escombros con gravedad. Disenado para leer PESO; curvas y colores tuneables en el inspector. |
| [[Trail]] | Estela de la hoja. **No** es one-shot ni sale por `VfxInjector`: genera su geometria en runtime y lo prenden las ventanas de dano del golpe. Su color dice si el golpe pago barra. |
| `SwordSlashWave` | Onda de corte de la [[Espada]] (`visual/vfx_sword_slash.tscn`): la media luna que sale del tap atras + X con RT. Tampoco sale por `VfxInjector` — **tiene hitbox propia**, ver abajo. |

## El impacto vive en el ENEMIGO, y la hoja solo lo apunta

El impacto sale en `WeaponBase._on_hit`, y ahi hay tres datos que decidir:

| Dato | De donde sale | Por que |
|---|---|---|
| Padre | El enemigo golpeado (`Hurtbox.owner_node`). | El golpe es algo que le pasa a **él**: tiene que viajar con él. Colgado del mundo en una posicion fija, un enemigo empujado o lanzado deja el efecto flotando atras. |
| Posicion | La caja de sus **meshes visibles** (`_hit_vfx_bounds`), con el punto de la hoja recortado dentro y hundido segun `hit_vfx_inset`. | La mesh dice donde esta el cuerpo de verdad. La capsula de fisica es un cilindro fijo y la hitbox es **generosa a proposito** —se ensancha por feel—, asi que ninguna de las dos sabe donde termina el enemigo. |
| Orientacion | `RibbonTrail.sweep_direction()`: por donde iba la punta de la hoja. | Es lo unico que tiene que ser exacto. Un impacto sin direccion sale de frente y deja de leer como corte. |

> [!important] El punto de la hoja se RECORTA contra la mesh
> Un golpe que conecta con el borde generoso del hurtbox tiene la hoja lejos del cuerpo; sin
> recortar, el tajo salia **al lado** del enemigo. La caja de la mesh es la que decide que es
> "encima del enemigo", y `hit_vfx_inset` (0.45) lo hunde desde la piel hacia el centro.
>
> Se une el AABB de cada `MeshInstance3D` visible: eso deja fuera el ragdoll (oculto) y los emisores
> de particulas, y sigue la pose del maniqui. Un enemigo sin ninguna mesh visible cae al centro del
> hurtbox. Un `Marker3D` llamado `HitVfxOrigin` en el enemigo pisa el centro calculado, por si algun
> enemigo raro lo necesita — hoy ninguno lo usa.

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

> [!important] El tajo del impacto es un PERFIL, no un recorte de discos
> El primer intento reuso la media luna de la onda y a esa escala leia como una **"C"**: una media
> luna es un arco. Aplanar el arco subiendo su radio tampoco sirve — le manda las puntas fuera del
> quad y queda cortado en seco a los costados. Intersecar los dos discos (una lente) ya sale recto,
> pero su perfil es un circulo y engorda las puntas.
>
> Lo que funciona es calcular el grosor directo: `belly · (1 - (y/span)²)^taper`. Gordo al centro,
> cero exacto en las puntas, y `slash_taper` decide cuanto se demora en afilar (0.5 = la elipse de
> la lente; mas alto = agujas). Las tres medidas son las que uno quiere pensar, sin radios de por
> medio, y la forma no puede salirse del quad.

> [!important] El tajo se colorea de ADENTRO hacia afuera
> Contorno **tomate**, nucleo **amarillo** y mas brillante. La primera version lo pintaba de un borde
> al otro (filo amarillo adelante, panza apagada atras) y eso lee como una **hoja**, no como una
> herida: parecia que se veia el metal, no el corte.
>
> El nucleo se mide en fracciones del GROSOR LOCAL (`core_width`), no en UV: asi se afina solo donde
> el tajo se afina y siempre queda orillado de tomate, muevas el `belly` que muevas. `core_length` lo
> cierra en lente antes de las puntas para que el amarillo no sea una espina de punta a punta.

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

## Frontera: que NO es VFX

Los shaders que pintan el MUNDO tienen dueño propio y no viven en este nodo, aunque compartan
carpeta:

- `world_scan.gdshader` → [[World Switch]]
- `other_world_shell.gdshader` → [[Colores de mundo]]
- `camera_occlusion_fade.gd` → [[Occlusion Fade de Camara]]
- El glow de carga de la hoja y las motas de sweet spot viven en `WeaponBase` → [[Combate]], [[Sweet Spots]]

## Pendiente H1

- Aprobar jugando los dos impactos: `VfxMaceImpact` (PESO) y `VfxSwordImpact` (CORTE). Arte final
  para H3: blob del flash con caracter romo y ruido de grietas del anillo en el Mazo; el tajo de la
  Espada es SDF puro y aguanta H3 sin textura, pero sus motas piden un sprite propio.
- El amarillo→tomate del tajo convive con el azul/rojo de la [[Trail|estela]] y el naranja del glow
  de carga: el tajo es el unico que sale AL CONECTAR, asi que hoy no se pisan, pero el naranja de
  carga y el tomate del impacto son el mismo vocabulario y hay que decidirlo junto.
- Re-ubicar el feedback de stun y poise-chip: pintaba la capsula del player, que quedo invisible al
  entrar el maniqui UAL (ver [[Player]]).
- Tunear la estela jugando (ver [[Trail]]).
- La onda de corte **desaparece de golpe** al vencer su `lifetime`: no tiene fade de salida.

## Relacionado

- [[Trail]]
- [[Humo del Push]]
- [[Animacion]]
- [[Combate]]
- [[Direccion de Arte]]
- [[Brazo]]
