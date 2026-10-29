class_name WeaponTuning extends Resource
## Tuning común de cualquier arma (ex campos serializados de WeaponBase.cs).
## Cada arma concreta lo extiende (SwordTuning) y su instancia .tres vive en data/.

@export var swing_time := 0.1
## Recovery tras COMPLETAR un combo (finisher incluido), en segundos: ventana muerta en la
## que no puede arrancar otro combo (terrestre o aéreo; los taps se ignoran). Cortar el
## combo a mitad no lo cobra, y los cargados X/Y no se bloquean.
@export var combo_recovery := 0.7
@export var kills_to_upgrade := 20
@export var max_level := 3
@export var stun: StunSettings

# El grupo "Mano" (hand_height, hand_radius, hand_rest_yaw) se borró con el swing procedural: el
# arma ya no orbita al jugador colgada de un radio, cuelga del hueso de la mano y la pone la
# animación. Dónde queda el arma respecto del hueso lo tunea PlayerAnimationController
# (hand_attach_offset / hand_attach_rotation_degrees), que es uno para todas las armas.

@export_group("Combo aéreo")
## Duración de cada golpe aéreo.
@export var air_step_time := 0.12
## Ventana para encadenar el siguiente tap aéreo.
@export var air_combo_window := 0.45
## Esperar esto tras el 1er golpe cambia de rama.
@export var air_wait_branch_threshold := 0.3
## Spike: velocidad hacia abajo en el finisher aéreo de la rama base.
@export var air_spike_down_speed := 30.0
## La 1ra vuelta de la rama espera eleva un poco al jugador.
@export var air_wait_spin_hop := 4.0

@export_group("Float por impacto aéreo")
## Hold del JUGADOR al conectar un golpe aéreo NORMAL con esta arma (request_float). Se renueva por
## golpe (el Floater usa max()), así queda "colgado" durante el combo y cae al dejar de pegar —
## simétrico al air_hit_enemy_floater del enemigo. duration 0 = sin hang; fall_scale 0 = hold total,
## 0.15 = deriva lenta (como el juggle). Ver combat/floater.gd y obsidian/Plan Autoridad Vertical.
@export var air_hit_player_floater: FloaterSettings
## Fracción del momentum HORIZONTAL (bump) que sobrevive cada golpe aéreo normal (el corte de la
## vertical lo hace el Floater; esto es aparte y horizontal). 1.0 = no frena; 0.0 = lo mata.
@export_range(0.0, 1.0) var air_hit_momentum_keep := 0.3
## Whiff aereo: si la ventana de un golpe en el aire cierra SIN conectar, se le suma esto a la escala
## de caida del float que tenga el Player (el del paso: 0.1 pasa a 0.6). 0 = el whiff no cambia nada.
@export_range(0.0, 1.0, 0.05) var air_whiff_fall_scale_bonus := 0.5
## Whiff aereo: fraccion del float que le QUEDA al Player tras el golpe que no conecto (0.5 = la
## mitad de lo que faltaba; 1 = el whiff no acorta el float; 0 = lo corta en el acto).
@export_range(0.0, 1.0, 0.05) var air_whiff_float_time_scale := 0.5

@export_group("Push")
## Arco del empujón (velocidad + altura + cierre), inyectable por arma. Lo usa cualquier
## ataque que arme un push, en tierra o en el aire — no solo el finisher aéreo.
@export var push: PushSettings
## Fracción del swing a la que se cobra el push (0.5 = a mitad del golpe). Bajarlo adelanta
## el impacto y deja los frames finales como recovery cancelable.
@export_range(0.0, 1.0, 0.05) var push_at := 1.0

@export_group("Parry (poise que inflige y hitstop)")
## Poise que mete un parry hecho con un golpe NORMAL de esta arma (aéreo o suelo comparten valor).
## Solo poise, sin HP: si quiebra la reserva del enemigo → estado vulnerable cian + stun (ParryTuning).
@export var parry_poise_normal := 4.0
## Poise que mete un parry hecho con el CARGADO X (aéreo o suelo comparten valor).
@export var parry_poise_charged_x := 6.0
## Poise que mete un parry hecho con el CARGADO Y (aéreo o suelo comparten valor).
@export var parry_poise_charged_y := 8.0
## Frames (a 60 Hz reales) que dura el frenado del juego entero cuando esta arma parrea a un enemigo.
## 0 lo apaga.
@export_range(0, 60, 1, "suffix:frames") var parry_hitstop_frames := 30
## Velocidad del juego a lo largo de esos frames (GameManager.hit_stop): X = avance (0 = el parry,
## 1 = el final), Y = escala de tiempo (0 = quieto, 1 = normal). Sin curva, quieto todo el rato.
@export var parry_hitstop_curve: Curve
## Pulso al parriar: el mismo del sweet spot (FOV + aberracion cromatica, GameManager.punch_pulse),
## con sus propios knobs. Arranca con el hitstop y dura esto en segundos reales. 0 = sin pulso.
@export_range(0.0, 3.0, 0.05, "suffix:s") var parry_pulse_duration := 0.9
## % de esa duracion que tarda el FOV en llegar a su pico.
@export_range(0.0, 100.0, 1.0, "suffix:%") var parry_fov_rise := 50.0
## % de la duracion que tarda el FOV en volver, justo despues del pico.
@export_range(0.0, 100.0, 1.0, "suffix:%") var parry_fov_fall := 50.0
## Lo mismo para la aberracion cromatica: % en activarse...
@export_range(0.0, 100.0, 1.0, "suffix:%") var parry_aberration_rise := 20.0
## ...y % en volver a la normalidad.
@export_range(0.0, 100.0, 1.0, "suffix:%") var parry_aberration_fall := 80.0
## Curva exponencial de las vueltas: mas alto = cae de golpe al principio. 0.1 ≈ lineal.
@export_range(0.1, 20.0, 0.1) var parry_pulse_falloff := 5.0
## Cuanto cambia el FOV en el pico, en % del FOV actual: negativo lo cierra (zoom), positivo lo
## abre. 0 = sin FOV (el giro de la camara hacia el parry sigue la misma curva igual).
@export_range(-90.0, 100.0, 1.0, "suffix:%") var parry_fov_boost := 0.0
## Aberracion cromatica en el pico. 0 = sin aberracion.
@export_range(0.0, 0.3, 0.001, "or_greater") var parry_aberration_amount := 0.3

@export_group("Finisher")
## Un golpe que dejaria al enemigo en 0 durante un gesto cargado, de sweet spot o pagado con meter
## (RT) NO lo mata en ese golpe: la muerte espera a que termine el gesto entero. Apagado = cada
## golpe mata apenas la vida llega a 0, como siempre. Ver PlayerFinisher.
@export var finisher_enabled := true
## Segundos que sobrevive en 0 un enemigo retenido si el gesto se CORTA (dodge, te pegan, otro
## ataque, cambio de arma). Pasado ese tiempo muere igual.
@export_range(0.0, 3.0, 0.05) var finisher_cut_death_delay := 0.5
## Tope de seguridad: ningun enemigo queda retenido en 0 mas que esto, termine o no el gesto.
@export_range(0.5, 10.0, 0.1) var finisher_max_hold := 3.0

@export_group("Meter")
## Meter ganado por matar con esta arma, en barras. Se suma aparte del impacto normal; los golpes
## que ya gastaron meter no acreditan ni este bono ni el del StunSettings.
@export var meter_gain_on_kill := 0.5

@export_group("Sweet spot (carga)")
## Segundo de carga en que ABRE la ventana de sweet spot, contado desde el press (no desde el
## hold threshold). Soltar el cargado dentro de la ventana lo convierte en sweet spot; el efecto
## extra lo pone cada arma. Es TIMING, no nivel de carga: seguir cargando la deja pasar.
@export var sweet_spot_start := 0.6
## Cuanto queda abierta la ventana, en segundos. Ventana = [start, start + duration].
@export var sweet_spot_duration := 0.4
## Segundos de tiempo real que se congela TODO (Player incluido, salvo el reloj) al acertar la
## ventana. 0 = sin pausa: el cargado sale en el acto.
@export_range(0.0, 2.0, 0.01, "suffix:s") var sweet_spot_freeze_duration := 0.4
## En que fraccion de esa pausa sale el cargado: el Player se descongela y ataca mientras el resto
## del mundo sigue quieto lo que falta. 1 = recien al terminar la pausa.
@export_range(0.0, 1.0, 0.01) var sweet_spot_release_at := 0.9
## Pulso al acertar (FOV + aberracion cromatica, ver GameManager.punch_pulse). Dura desde la pausa
## hasta que termina el cargado. Este es el % de esa duracion que tarda el FOV en abrirse.
@export_range(0.0, 100.0, 1.0, "suffix:%") var sweet_spot_fov_rise := 30.0
## % de la duracion que tarda el FOV en volver a la normalidad, justo despues de abrirse. Si
## rise + fall < 100 el FOV ya volvio antes de que termine el golpe; se recorta a lo que quede.
@export_range(0.0, 100.0, 1.0, "suffix:%") var sweet_spot_fov_fall := 70.0
## Lo mismo para la aberracion cromatica: % en activarse...
@export_range(0.0, 100.0, 1.0, "suffix:%") var sweet_spot_aberration_rise := 10.0
## ...y % en volver a la normalidad.
@export_range(0.0, 100.0, 1.0, "suffix:%") var sweet_spot_aberration_fall := 90.0
## Curva exponencial de las vueltas: mas alto = cae de golpe al principio y se asienta lento. 0.1 ≈
## lineal.
@export_range(0.1, 20.0, 0.1) var sweet_spot_pulse_falloff := 5.0
## Cuanto se abre el FOV en el pico, en % del FOV actual. 0 = sin FOV.
@export_range(0.0, 100.0, 1.0, "suffix:%") var sweet_spot_fov_boost := 20.0
## Aberracion cromatica en el pico (la camara lenta usa 0.012). 0 = sin aberracion.
@export_range(0.0, 0.3, 0.001, "or_greater") var sweet_spot_aberration_amount := 0.02
## Descuento de meter del cargado si sale en sweet spot. 0.3 = cuesta 30% menos barra.
@export_range(0.0, 1.0, 0.05) var sweet_spot_meter_discount := 0.3

@export_subgroup("Indicador visual")
## Color del nucleo del reloj (SweetSpotRing). Tambien pinta el preview de gasto en el HUD.
## La confirmacion del acierto es el propio reloj (clip UnidoRevienta), no un estallido aparte.
@export var sweet_spot_indicator_color := Color(1.0, 0.945, 0.82)

@export_group("Slash card")
## Arco de slash autorado (VfxSlashArc) de cada ANIMACION del arma, por nombre de clip
## (AttackClip.clip). Todo golpe que use ese clip —en cualquier combo, cargado o tap— lo dibuja en
## vez de la estela de la hoja, asi una animacion repetida no hay que configurarla golpe por golpe.
## Un clip con `play_backwards` lo barre espejado. AttackStep.slash pisa esta tabla para un golpe.
@export var slash_by_clip: Dictionary[StringName, SlashPlacement] = {}

@export_group("VFX de impacto")
## Efecto (ParticleBurstVFX, FlipbookVFX o Binbun) que se instancia en cada golpe conectado.
## null = sin VFX. Contrato: one_shot/play()/finished (ver VfxInjector).
@export var hit_vfx_scene: PackedScene
## Escala del VFX de impacto al instanciarse.
@export var hit_vfx_scale := 1.0
## Cuanto se HUNDE el efecto en el cuerpo golpeado: 0 lo deja donde toco la hoja (sobre la piel de la
## mesh), 1 lo manda al centro. Solo hace algo en un arma con estela, que es de donde sale la
## posicion de la hoja (ver WeaponBase._hit_vfx_point).
##
## Alto a proposito: pegado al filo el efecto aparece en el borde del enemigo o directamente al lado,
## y lee como que salio "donde quiso". El golpe se ve DENTRO del cuerpo; la hoja sigue mandando en la
## ORIENTACION, que es lo que tiene que ser exacto.
@export_range(0.0, 1.0) var hit_vfx_inset := 0.45

@export_subgroup("Golpe potenciado (RT / cargado)")
# Un golpe que costo barra o que salio con RT ya pega mas y empuja mas (ver AttackGlue.is_empowered_hit),
# pero se veia EXACTAMENTE igual que un tap suelto. Esto le da el escalon visual: mas grande y mas
# rojo. Es el mismo trio que mira `is_empowered_hit()` —cargado, RT y sweet spot—, o sea que no hay
# una regla nueva que aprender: si el golpe vale mas, se ve mas.
## Apaga el escalon visual del golpe potenciado: todos los impactos salen iguales.
@export var hit_vfx_empowered_enabled := true
## Cuanto MAS LARGO sale el tajo potenciado. Estira SOLO el largo (multiplica `slash_width`, que en
## el shader es el eje del largo): el grosor del filo queda igual, asi que el corte se alarga en vez
## de engordar. No es escala uniforme a proposito — un tajo mas gordo lee como mancha, no como un
## golpe mas fuerte. Un arma cuyo impacto no tenga tajo (el Mazo) lo ignora.
@export_range(1.0, 4.0, 0.05) var hit_vfx_empowered_length := 1.6
## Nucleo del tajo (el filo) en un golpe potenciado. Mas rojo que el amarillo normal.
@export var hit_vfx_empowered_tint := Color(1.0, 0.42, 0.13)
## Panza del tajo en un golpe potenciado. Va mas rojo todavia que el nucleo: el degrade entre los dos
## es lo que le da temperatura al corte (un arma sin panza, como el Mazo, lo ignora).
@export var hit_vfx_empowered_fringe := Color(1.0, 0.11, 0.06)
## Brillo del impacto potenciado. Es ABSOLUTO, no multiplica: pisa el `brightness` de la escena del
## efecto. Ojo — si subis el de la escena (hoy vfx_sword_impact esta en 1.0), subi tambien este o el
## golpe caro va a quemar MENOS que el normal.
@export_range(0.1, 6.0, 0.05) var hit_vfx_empowered_brightness := 1.35

@export_group("Hit-slow (animacion del golpe)")
# Al conectar, SOLO la animacion del swing se frena y despues se pone al dia: el resto del juego
# (fisica, enemigos, camara, relojes del ataque) sigue a velocidad normal. El tiempo que la animacion
# pierde en el frenon lo devuelve acelerando en la recuperacion, asi termina exactamente donde el
# reloj del golpe la espera y ventanas y combos no se desincronizan (ver AttackClipPlayer).
## Apaga el frenon: el swing sigue de largo al conectar.
@export var hit_slow_enabled := true
## Velocidad de la animacion en lo mas hondo del frenon (1 = sin frenar, 0 = congelada).
@export_range(0.0, 1.0, 0.01) var hit_slow_speed := 0.25
## Lo mismo para el golpe potenciado (RT / cargado / sweet spot, ver is_empowered_hit): frena mas.
@export_range(0.0, 1.0, 0.01) var hit_slow_empowered_speed := 0.1
## Segundos que dura el frenon. La caida a la velocidad minima es un cuarto de seno en el primer
## tercio; el resto se sostiene abajo.
@export_range(0.0, 0.5, 0.005, "suffix:s") var hit_slow_hold := 0.1
## Segundos que tarda en volver a velocidad 1 Y ponerse al dia. Cuanto mas corto, mas fuerte el
## latigazo del remate (tiene que devolver el mismo tiempo en menos segundos).
@export_range(0.01, 0.5, 0.005, "suffix:s") var hit_slow_recover := 0.15

@export_group("VFX de push")
# Un push no es un golpe mas: el cuerpo SALE DISPARADO. Por eso tiene efecto propio y no alcanza
# con el de impacto — este sale solo en el golpe que empuja, encima del cuerpo empujado, y marca
# el punto del que arranco el arco.
## Estallido que se instancia sobre CADA cuerpo que este golpe empuja. null = sin VFX. Mismo
## contrato que hit_vfx_scene (one_shot/play()/finished, ver VfxInjector).
@export var push_vfx_scene: PackedScene
## Escala del estallido de push al instanciarse. Mas grande que el de impacto: el push mueve mas.
@export var push_vfx_scale := 1.9
## Cuanto se HUNDE el estallido en el cuerpo empujado: 0 lo deja DONDE EL ARMA LO AGARRO (sobre la
## piel de la mesh), 1 lo manda al centro. Mismo criterio que hit_vfx_inset pero knob aparte, porque
## los dos efectos quieren cosas opuestas: el impacto se hunde para leer como un golpe DENTRO del
## cuerpo, y el push tiene que quedarse en el contacto — es la puerta por la que el enemigo sale
## disparado, y hundido en el centro se lee como que el estallido lo sigue en vez de marcar de donde
## arranco (ver WeaponBase._push_vfx_point).
@export_range(0.0, 1.0) var push_vfx_inset := 0.0

@export_group("VFX de parry")
## Efecto que se instancia al conectar un parry (contacto de la hoja con la hurtbox dentro de la
## ventana). null = sin VFX. Solo dispara en el parry melee — el deflect de proyectil no lo usa
## (ver WeaponBase._on_parried). Mismo contrato que hit_vfx_scene (one_shot/play()/finished).
@export var parry_vfx_scene: PackedScene
## Escala del VFX de parry al instanciarse.
@export var parry_vfx_scale := 1.0
## Multiplica la duracion del VFX de parry (si expone `duration`), sin tocar la escena compartida.
## 1.0 = duracion original.
@export var parry_vfx_duration_scale := 1.0

## True si un hold sostenido `held` segundos cae dentro de la ventana de sweet spot.
## sweet_spot_duration <= 0 desactiva el sweet spot del arma entera.
func in_sweet_spot(held: float) -> bool:
	if sweet_spot_duration <= 0.0:
		return false
	return held >= sweet_spot_start and held <= sweet_spot_start + sweet_spot_duration

## Multiplicador del costo en barras de un cargado, ya con el descuento del sweet spot.
func meter_cost_scale(sweet_spot: bool) -> float:
	return 1.0 - sweet_spot_meter_discount if sweet_spot else 1.0
