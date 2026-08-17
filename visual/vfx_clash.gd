@tool
class_name VfxClash extends Node3D
## Estallido de CHOQUE: el efecto del parry (dos armas se traban) y del push (un cuerpo sale
## disparado). Los dos eventos dicen lo mismo — una fuerza se freno en seco contra algo y se
## descargo hacia afuera desde el punto de contacto — asi que comparten efecto y se separan por
## color y escala desde el tuning del arma.
##
## No es un corte (eso es VfxSwordImpact) ni un aplaste (eso es VfxMaceImpact): es un IMPACTO DURO,
## y lo que lo firma es el aro con las puntas saliendo de el.
##
## Las capas son todas el mismo shader (visual/vfx_clash_layer.gdshader) sobre un quad billboard; lo
## unico que las separa es su textura, sus curvas y su color. Hoy son tres:
##
##   Ring      (SDF, sin textura)  - Base. El aro del choque. Va hueco: el centro relleno lee como
##                                   una pelota de luz en vez de un impacto.
##   Star      (t_flare81)         - Highlight. La cruz larga que atraviesa el aro. Es lo mas
##                                   notorio: vende el frame exacto del choque.
##   StarMinor (t_flare81, +30 deg)- Support. La misma cruz girada y mas chica: entre las dos dan
##                                   ocho puntas de largos distintos y rompen la simetria perfecta.
##
## NO lleva particulas. Tuvo un emisor de motas y se saco: era la unica capa que quedaba en aditivo,
## asi que contra el gris claro del mundo reventaba a blanco puro y tapaba el aro (ver el comentario
## de blending en el shader). Si alguna vez vuelven, tienen que ir en mezcla como el resto.
##
## La cantidad de capas NO esta fijada en ningun lado: el script toma como capa a cualquier hijo
## `Layer*` con ShaderMaterial, asi que sumar o sacar una es tocar la escena y nada mas.
##
## Contrato VfxInjector: one_shot / play() / finished (+ tint_color/brightness para apply_look).
##
## El script NO decide timing: solo corre `progress` 0->1 sobre `duration` y se lo pasa a los
## materiales. La forma de cada capa vive en sus curvas del inspector, para tunear el feel sin tocar
## codigo ni recompilar el shader.

signal finished

## Contrato VfxInjector. Un estallido es siempre one-shot; el flag existe para el duck typing.
@export var one_shot := true
## Segundos que dura el estallido. Corto a proposito: un choque es seco.
## WeaponTuning.parry_vfx_duration_scale lo estira sin tocar esta escena compartida.
@export var duration := 0.28

@export_group("Color")
## EL knob de color del efecto. Multiplica el tinte propio de cada capa, asi que recolorea el
## estallido entero conservando las relaciones entre capas (la cruz sigue siendo mas clara que la
## onda). Blanco = los colores tal cual estan en la escena. Es tambien lo que pisa `apply_look`.
@export var tint_color := Color.WHITE:
	set(v):
		tint_color = v
		_apply_look()
## Multiplica el color del NUCLEO de cada capa (lo que se ve donde la textura satura). Separarlo de
## `tint_color` permite un choque de cuerpo frio y centro caliente, o al reves, con dos knobs.
@export var core_tint := Color.WHITE:
	set(v):
		core_tint = v
		_apply_look()
## Brillo. Con `blend_mix` (ver el shader) esto ya no suma luz al fondo: multiplica el color, y por
## encima de 1 dispara el bloom del mundo (`glow_hdr_threshold` = 1.0) sin comerse la silueta.
## Moderado a proposito: el mundo de Egoist es gris claro y pasarse devuelve la bola blanca.
@export var brightness := 1.6:
	set(v):
		brightness = v
		_apply_look()
## false conserva la paleta autorada y la multiplica (armas); true sustituye la paleta completa
## manteniendo formas, curvas y timing (variante traversal del bloque de sprint).
@export var replace_colors := false:
	set(v):
		replace_colors = v
		_apply_look()

## Boton de tuning en editor, mismo patron que VfxMaceImpact/VfxRadialBurst.
@warning_ignore("unused_private_class_variable")
@export_tool_button("Play") var _play_button := func() -> void: play()

## Las capas y su color de ESCENA. El tinte del inspector multiplica estos valores en vez de
## pisarlos, asi que hay que leerlos una sola vez y antes de escribir nada: releerlos despues
## acumularia el multiplicador sobre si mismo en cada cambio de color.
var _layers: Array[ShaderMaterial] = []
## Los MeshInstance3D de cada capa, en el MISMO orden que `_layers`. Se guardan al recogerlos en vez
## de volver a buscarlos por material cada vez que el efecto arranca y termina.
var _layer_meshes: Array[MeshInstance3D] = []
var _base_tints: Array[Color] = []
var _base_cores: Array[Color] = []
var _tween: Tween

func _ready() -> void:
	_grab_materials()
	_apply_look()

func play() -> void:
	_grab_materials()
	_apply_look()  # restaura el color despues de un one-shot anterior
	if _tween != null:
		_tween.kill()
	for mesh in _layer_meshes:
		mesh.visible = true
	_apply_progress(0.0)
	_tween = create_tween()
	_tween.tween_method(_apply_progress, 0.0, 1.0, maxf(0.01, duration))
	_tween.finished.connect(_on_core_done, CONNECT_ONE_SHOT)

## Vida del nucleo, 0->1. Las curvas de cada material deciden la forma; esto solo reparte el reloj.
func _apply_progress(t: float) -> void:
	for layer in _layers:
		layer.set_shader_parameter(&"progress", t)

## Termino: se apagan las capas y se avisa. Todo el efecto vive dentro de `duration` —no hay nada
## con lifetime propio que pueda quedar en el aire—, asi que `finished` (que VfxInjector conecta a
## queue_free) sale de una.
func _on_core_done() -> void:
	for mesh in _layer_meshes:
		mesh.visible = false
	finished.emit()

## Toma como capa a TODOS los hijos cuyo nombre empiece con `Layer` — el mismo patron que los
## `Slash*` de VfxSwordImpact. Sumar o sacar una capa del choque es duplicar un nodo en la escena y
## cambiarle la textura: ni el script ni el shader se enteran.
func _grab_materials() -> void:
	if not _layers.is_empty():
		return
	for child: Node in get_children():
		if not child.name.begins_with("Layer"):
			continue
		var mesh := child as MeshInstance3D
		if mesh == null:
			continue
		var mat := mesh.material_override as ShaderMaterial
		if mat == null:
			continue
		_layers.append(mat)
		_layer_meshes.append(mesh)
		_base_tints.append(_param_color(mat, &"tint"))
		_base_cores.append(_param_color(mat, &"core_color"))

func _apply_look() -> void:
	_grab_materials()
	for index in _layers.size():
		var mat := _layers[index]
		mat.set_shader_parameter(&"tint", tint_color if replace_colors \
				else _base_tints[index] * tint_color)
		mat.set_shader_parameter(&"core_color", core_tint if replace_colors \
				else _base_cores[index] * core_tint)
		mat.set_shader_parameter(&"brightness", brightness)

## Lee un color del material tolerando que el parametro no este seteado todavia (devuelve blanco, que
## es la identidad del multiplicador).
func _param_color(mat: ShaderMaterial, param: StringName) -> Color:
	var value: Variant = mat.get_shader_parameter(param)
	return value if value is Color else Color.WHITE
