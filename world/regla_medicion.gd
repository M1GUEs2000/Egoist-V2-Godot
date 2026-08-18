@tool
extends MeshInstance3D

## Regla de medicion 3D: cintas planas apoyadas en el piso que marcan distancias
## cada `paso` metros desde este nodo, en una sola direccion horizontal, con el
## numero de metros al costado de cada marca.
##
## Geometria propia con ImmediateMesh + Label3D para los numeros, sin addons: se
## dibuja igual en el editor y corriendo. El origen es la posicion de este nodo:
## donde lo pongas, ahi esta la marca 0.
##
## Las etiquetas son un pool fijo creado UNA vez de forma diferida. Crear o liberar
## nodos desde `_process` en un script @tool crashea el editor, asi que aca solo se
## les cambia texto, color, posicion y visibilidad.

## Distancia entre marcas, en metros.
@export var paso: float = 2.0
## Distancia de la ultima marca, en metros.
@export var alcance: float = 20.0
## Largo de cada marca transversal, en metros.
@export var largo_marca: float = 2.0
## Ancho de las cintas, en metros de mundo (no pixeles: no depende de la resolucion).
@export var grosor: float = 0.15
## Direccion horizontal de la regla. Se aplana al plano XZ y se normaliza.
@export var direccion: Vector3 = Vector3(1.0, 0.0, 0.0)

## Dibuja la regla POR ENCIMA de todo, incluso a traves de paredes. Apagado, la
## regla queda tapada por la geometria como cualquier objeto solido.
@export var ver_a_traves: bool = false
## Levanta las cintas sobre el piso para que no peleen con el (z-fighting), en metros.
@export var alto_sobre_piso: float = 0.05

## Escribe los metros al lado de cada marca.
@export var mostrar_numeros: bool = true
## Altura del texto, en metros de mundo.
@export var tamano_numero: float = 0.6
## Cuanto se separa el numero del extremo de su marca, en metros.
@export var margen_numero: float = 0.4

## Color de la linea madre que va de 0 a `alcance`.
@export var color_eje: Color = Color(1.0, 1.0, 1.0)
## Color de cada marca intermedia.
@export var color_marca: Color = Color(0.15, 0.9, 1.0)
## Color de las marcas redondas (cada 10 m), que ademas se dibujan al doble de largo.
@export var color_hito: Color = Color(1.0, 0.75, 0.1)

const _HITO_CADA: float = 10.0
const _FUENTE_PX: int = 64
## Tope de marcas numerables. Mas alla de esto la regla dibuja pero no numera.
const _MAX_ETIQUETAS: int = 64

var _malla: ImmediateMesh
var _material: StandardMaterial3D
var _etiquetas: Array[Label3D] = []
var _pool_pedido: bool = false
var _firma: Array = []


func _process(_delta: float) -> void:
	if not _pool_pedido:
		_pool_pedido = true
		_armar_pool.call_deferred()
		return

	# Se reconstruye solo cuando cambia algo (incluido arrastrar el nodo en el editor),
	# no todos los frames.
	var firma: Array = [
		paso, alcance, largo_marca, grosor, direccion,
		ver_a_traves, alto_sobre_piso,
		mostrar_numeros, tamano_numero, margen_numero,
		color_eje, color_marca, color_hito, global_position,
	]
	if firma == _firma:
		return
	_firma = firma
	_reconstruir()


## Crea el pool de etiquetas una sola vez, fuera de `_process`.
func _armar_pool() -> void:
	for i in _MAX_ETIQUETAS:
		var etiqueta := Label3D.new()
		etiqueta.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		etiqueta.font_size = _FUENTE_PX
		etiqueta.outline_size = 12
		etiqueta.outline_modulate = Color(0.0, 0.0, 0.0, 0.8)
		etiqueta.visible = false
		# Hijo interno: no se guarda en el .tscn, asi la escena no se ensucia.
		add_child(etiqueta, false, Node.INTERNAL_MODE_BACK)
		_etiquetas.append(etiqueta)

	# Invalida la firma para que el proximo `_process` dibuje ya con etiquetas.
	_firma = []


func _reconstruir() -> void:
	if _material == null:
		_material = StandardMaterial3D.new()
		_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_material.vertex_color_use_as_albedo = true
		_material.cull_mode = BaseMaterial3D.CULL_DISABLED
		material_override = _material
	_material.no_depth_test = ver_a_traves

	if _malla == null:
		_malla = ImmediateMesh.new()
		mesh = _malla

	_malla.clear_surfaces()

	var eje := Vector3(direccion.x, 0.0, direccion.z)
	if paso <= 0.0 or alcance <= 0.0 or grosor <= 0.0 or eje.is_zero_approx():
		_apagar_etiquetas_desde(0)
		return

	eje = eje.normalized()
	var lateral := eje.cross(Vector3.UP).normalized()
	var medio := grosor * 0.5
	var suelo := Vector3.UP * alto_sobre_piso

	_malla.surface_begin(Mesh.PRIMITIVE_TRIANGLES)

	# Linea madre, de la marca 0 hasta `alcance`.
	_cinta(suelo, suelo + eje * alcance, lateral * medio, color_eje)

	# El 0 del origen ocupa la primera etiqueta; las marcas siguen desde la 1.
	var usadas := 0
	if mostrar_numeros:
		_ubicar_numero(usadas, 0.0, eje, lateral, largo_marca * 0.5, color_eje)
		usadas += 1

	# Marcas transversales, cada `paso` metros.
	var distancia := paso
	while distancia <= alcance + 0.001:
		var es_hito := is_equal_approx(fmod(distancia, _HITO_CADA), 0.0)
		var mitad := largo_marca * (1.0 if es_hito else 0.5)
		var centro := suelo + eje * distancia
		var color := color_hito if es_hito else color_marca
		_cinta(centro - lateral * mitad, centro + lateral * mitad, eje * medio, color)

		if mostrar_numeros and usadas < _etiquetas.size():
			_ubicar_numero(usadas, distancia, eje, lateral, mitad, color)
			usadas += 1

		distancia += paso

	_malla.surface_end()
	_apagar_etiquetas_desde(usadas)


## Un quad plano de `desde` a `hasta`, ensanchado `ancho` hacia cada lado.
func _cinta(desde: Vector3, hasta: Vector3, ancho: Vector3, color: Color) -> void:
	var a := desde - ancho
	var b := desde + ancho
	var c := hasta + ancho
	var d := hasta - ancho
	for vertice: Vector3 in [a, b, c, a, c, d]:
		_malla.surface_set_color(color)
		_malla.surface_add_vertex(vertice)


func _ubicar_numero(
		indice: int,
		metros: float,
		eje: Vector3,
		lateral: Vector3,
		mitad_marca: float,
		color: Color,
) -> void:
	var etiqueta := _etiquetas[indice]
	var redondo := roundi(metros)
	etiqueta.text = "%d" % redondo if is_equal_approx(metros, float(redondo)) else "%.1f" % metros
	etiqueta.modulate = color
	etiqueta.no_depth_test = ver_a_traves
	etiqueta.pixel_size = tamano_numero / float(_FUENTE_PX)
	etiqueta.position = (
		eje * metros
		+ lateral * (mitad_marca + margen_numero)
		+ Vector3.UP * (alto_sobre_piso + tamano_numero * 0.5)
	)
	etiqueta.visible = true


func _apagar_etiquetas_desde(indice: int) -> void:
	for i in range(indice, _etiquetas.size()):
		_etiquetas[i].visible = false
