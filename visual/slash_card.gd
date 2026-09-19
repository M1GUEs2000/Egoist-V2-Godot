@tool
class_name SlashCard extends Node3D
## Carta de arco del gesto de arma: la forma autorada del tajo, que barre de una punta a la otra.
## Es la pieza que la boveda tenia planificada para reemplazar a la estela procedural (ver Trail).
##
## Una capa sola, a proposito: la malla (SlashCardMesh) pone la FORMA, el barrido sobre UV.x pone el
## HIGHLIGHT y las lenguas del borde interior el SUPPORT. Las tres viven en el mismo shader y la
## misma malla, que es la preferencia del proyecto: menos overdraw y menos draw calls que apilar
## capas.
##
## Contrato VfxInjector: one_shot / play() / finished (+ tint_color / fringe_color / brightness para
## apply_look). Es lo que la hace declarable como PackedScene en cualquier tuning sin envolverla.
##
## A diferencia de la estela, la carta NO muestrea el hueso de la hoja: no dibuja por donde paso el
## filo, dibuja el gesto. Por eso quien la instancie tiene que ubicarla y orientarla — no se alinea
## sola con el swing.

signal finished

## Contrato VfxInjector. La carta es siempre one-shot; el flag existe para el duck typing.
@export var one_shot := true
## Segundos que dura el barrido completo. Se calibra contra el largo del golpe: los pasos de la
## cadena rondan 0.4 s, y una carta que sobrevive al golpe se lee desprendida del arma.
@export var duration := 0.22

@export_group("Color")
## Filo EXTERIOR del arco, el borde limpio. Contrato apply_look.
@export var tint_color := Color(1.0, 0.92, 0.96):
	set(v):
		tint_color = v
		_apply_look()
## Punta de las LENGUAS del borde interior. El degrade entre los dos es lo que le da direccion al
## corte: el filo va casi blanco y las lenguas se van al color del gesto.
@export var fringe_color := Color(1.0, 0.36, 0.55):
	set(v):
		fringe_color = v
		_apply_look()
## Brillo; >1 empuja el bloom del proyecto.
@export var brightness := 1.4:
	set(v):
		brightness = v
		_apply_look()

@export_group("Movimiento")
## Por que punta ARRANCA el tajo. false = por el filo ancho; true = por la aguja del inicio.
## Invierte el barrido y las lenguas juntos: las lenguas van detras del barrido, y dando vuelta solo
## una el tajo se dibuja hacia un lado con las llamas apuntando al otro.
##
## Vive aca y no solo en el material porque los gestos del arma barren para los dos lados: asi cada
## instancia lo decide sin necesitar una escena por sentido.
@export var reversed := true:
	set(v):
		reversed = v
		_apply_look()
## Progress (0->1) -> posicion del barrido a lo largo del arco. Su rango util arranca por debajo de 0
## y termina por encima de 1: fuera de ese intervalo el gradiente clampea y la carta esta entera o
## ida del todo, que es lo que da el frame completo y el corte limpio al final.
@export var wipe_curve: Curve
## Progress (0->1) -> hasta donde llega la banda desde el filo exterior (`band_fill` del shader).
## Es el grosor del tajo a lo largo de su vida: abre ancho y se cierra a un hilo. Plano = grosor
## constante. Las lenguas del borde interior crecen con el, porque salen desde este borde.
@export var fill_curve: Curve

## Boton de tuning en editor, mismo patron que VfxSwordImpact.
@warning_ignore("unused_private_class_variable")
@export_tool_button("Play") var _play_button := func() -> void: play()

@onready var _card: MeshInstance3D = get_node_or_null("Card")

var _mat: ShaderMaterial
var _tween: Tween

func _ready() -> void:
	_grab_material()
	_apply_look()

func play() -> void:
	_grab_material()
	if _tween != null:
		_tween.kill()
	_apply_progress(0.0)
	_tween = create_tween()
	_tween.tween_method(_apply_progress, 0.0, 1.0, duration)
	_tween.finished.connect(_on_done, CONNECT_ONE_SHOT)

## Vida de la carta, 0->1. Las curvas deciden la forma del movimiento; esto solo las muestrea.
func _apply_progress(t: float) -> void:
	if _mat == null:
		return
	if wipe_curve != null:
		_mat.set_shader_parameter(&"wipe_offset", wipe_curve.sample_baked(t))
	if fill_curve != null:
		_mat.set_shader_parameter(&"band_fill", fill_curve.sample_baked(t))

## La carta NO se oculta al terminar: el final de `wipe_curve` ya la deja en alpha 0. Tocar
## `visible` desde un @tool es una trampa — el boton Play del editor dejaba el nodo oculto y ese
## `visible = false` se guardaba en la escena, asi que al reabrirla no se veia nada.
func _on_done() -> void:
	finished.emit()

func _grab_material() -> void:
	if _mat != null:
		return
	if _card == null:
		_card = get_node_or_null("Card")
	if _card != null:
		# resource_local_to_scene: sin eso todas las cartas instanciadas comparten el material y se
		# pisan el `wipe_offset` entre si, que es el mismo bug que el tutorial marca al final.
		_mat = _card.material_override as ShaderMaterial

func _apply_look() -> void:
	_grab_material()
	if _mat == null:
		return
	_mat.set_shader_parameter(&"tint", tint_color)
	_mat.set_shader_parameter(&"fringe_tint", fringe_color)
	_mat.set_shader_parameter(&"brightness", brightness)
	_mat.set_shader_parameter(&"reversed", reversed)
