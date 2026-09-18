@tool
class_name AnimePlantBuilder extends RefCounted
## Geometria del generador de Blender en coordenadas canonicas Z-arriba.
## Convierte a Y-arriba al crear las mallas. No consulta escenas ni terreno.

class Geometry:
	var vertices: PackedVector3Array = PackedVector3Array()
	var normals: PackedVector3Array = PackedVector3Array()
	var indices: PackedInt32Array = PackedInt32Array()
	var variation: PackedFloat32Array = PackedFloat32Array()

	func polygon(points: PackedVector3Array, normal: Vector3, tint: float) -> void:
		var start: int = vertices.size()
		for point: Vector3 in points:
			vertices.append(point)
			normals.append(normal)
			variation.append(tint)
		for i: int in range(1, points.size() - 1):
			# Godot uses clockwise front faces.
			indices.append_array(PackedInt32Array([start, start + i + 1, start + i]))

	func tube(points: PackedVector3Array, radii: PackedFloat32Array, sides: int) -> void:
		var start: int = vertices.size()
		for k: int in points.size():
			var tangent: Vector3 = (points[mini(k + 1, points.size() - 1)] - points[maxi(k - 1, 0)]).normalized()
			var axis: Vector3 = tangent.cross(Vector3(0, 1, 0)).normalized()
			if axis.length_squared() < 0.01:
				axis = Vector3.RIGHT
			var other: Vector3 = tangent.cross(axis).normalized()
			for j: int in sides:
				var angle: float = float(j) * TAU / sides
				var normal: Vector3 = cos(angle) * axis + sin(angle) * other
				var radius: float = radii[k] * (1.0 + 0.06 * sin(j * 3 + k))
				vertices.append(points[k] + radius * normal)
				normals.append(normal)
				variation.append(0.96)
		for k: int in range(points.size() - 1):
			for j: int in sides:
				var a: int = start + k * sides + j
				var b: int = start + k * sides + (j + 1) % sides
				indices.append_array(PackedInt32Array([a, b + sides, b, a, a + sides, b + sides]))
		for i: int in range(1, sides - 1):
			indices.append_array(PackedInt32Array([start, start + i, start + i + 1]))
			var end: int = start + (points.size() - 1) * sides
			indices.append_array(PackedInt32Array([end, end + i + 1, end + i]))

	func mesh() -> ArrayMesh:
		if vertices.is_empty():
			return null
		var arrays: Array = []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = vertices
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_INDEX] = indices
		var colors: PackedColorArray = PackedColorArray()
		for i: int in vertices.size():
			colors.append(Color(0.0, variation[i] * 0.5, 0.0))
		arrays[Mesh.ARRAY_COLOR] = colors
		var result: ArrayMesh = ArrayMesh.new()
		result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		return result


static func build(p: AnimePlantTuning) -> Dictionary:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = p.seed_value
	var crowns: Array[Vector3] = []
	var scales: Array[Vector3] = []
	for i: int in maxi(1, p.crown_count):
		var center: Vector3 = Vector3.ZERO
		var size: Vector3 = Vector3.ONE
		if p.form == 0 or p.form == 4:
			if i == 0:
				center = Vector3(0.1, 0.1, 6.65)
				size = Vector3(1.5, 1.35, 0.98)
			else:
				var inner: int = maxi(1, roundi((p.crown_count - 1) * 0.44))
				var ring: int = 0 if i <= inner else 1
				var count: int = inner if ring == 0 else maxi(1, p.crown_count - 1 - inner)
				var index: int = i - 1 if ring == 0 else i - 1 - inner
				var angle: float = float(index) * TAU / count + ring * 0.39
				var radius: float = 1.45 if ring == 0 else 2.35
				var z: float = (5.95 if ring == 0 else 4.95) + (p.crown_start - 0.59) * 5.0
				center = Vector3(cos(angle) * radius, sin(angle) * radius * 0.84, z + rng.randf_range(-0.3, 0.3))
				var base: float = 1.22 if ring == 0 else 1.16
				size = Vector3(base * rng.randf_range(0.87, 1.15), base * rng.randf_range(0.9, 1.14), base * p.crown_flatness)
			if p.form == 4:
				center.x += pow(center.z / 7.0, 1.5) * 2.0
				center.z += 0.13 * center.x
		elif p.form == 2:
			var t: float = float(i) / maxi(1, p.crown_count - 1)
			var angle: float = i * 2.399
			var radius: float = (1.0 - t) * 1.5
			center = Vector3(cos(angle) * radius, sin(angle) * radius, p.crown_start * 5.0 + (7.0 - p.crown_start * 5.0) * t)
			var base: float = 1.48 * (1.0 - t) + 0.22
			size = Vector3(base, base, base * p.crown_flatness)
		elif p.form == 3:
			var angle: float = i * 2.399
			var radius: float = 0.0 if i == 0 else 1.6 * sqrt(float(i) / maxi(1, p.crown_count - 1))
			center = Vector3(cos(angle) * radius, sin(angle) * radius, 1.45 + 0.6 * (1.0 - radius / 1.6) + rng.randf_range(-0.2, 0.2))
			size = Vector3(1.25, 1.15, 1.25 * p.crown_flatness)
		else:
			var t: float = float(i) / maxi(1, p.crown_count - 1)
			var angle: float = i * 2.399
			var radius: float = 2.4 * (1.0 - 0.6 * t)
			center = Vector3(cos(angle) * radius, sin(angle) * radius, p.crown_start * 5.0 + (7.0 - p.crown_start * 5.0) * t)
			var base: float = 1.05 - 0.25 * t
			size = Vector3(base, base * 0.95, base * p.crown_flatness)
		center.x += p.lean * pow(center.z / 7.0, 1.5)
		crowns.append(center)
		scales.append(size * p.crown_size)

	var trunk: Geometry = Geometry.new()
	var leaves: Geometry = Geometry.new()
	var stem_top: float = 0.0
	var global_center: Vector3 = Vector3.ZERO
	for center: Vector3 in crowns:
		stem_top = maxf(stem_top, center.z)
		global_center += center
	global_center /= crowns.size()
	if p.form == 3:
		stem_top = 0.7
	var points: PackedVector3Array = PackedVector3Array()
	for k: int in 8:
		points.append(_stem(stem_top * k / 7.0, stem_top, p))
	trunk.tube(points, _radii([0.49, 0.32, 0.26, 0.22, 0.17, 0.12, 0.07, 0.015], p.trunk_width), 10)
	# Raices separadas: las construye el adaptador de suelo, nunca quedan horneadas flotando.
	for i: int in crowns.size():
		var center: Vector3 = crowns[i]
		var origin: Vector3 = _stem(minf(stem_top * 0.85, center.z * 0.58), stem_top, p)
		var middle: Vector3 = origin.lerp(center, 0.52) + Vector3(0, 0, -0.24)
		trunk.tube(PackedVector3Array([origin, middle, center - Vector3(0, 0, 0.16), center + Vector3(0.1, 0, 0.24)]), _radii([0.105, 0.067, 0.03, 0.005], p.trunk_width), 7)
		for side: int in [-1, 1]:
			var end: Vector3 = center + Vector3(sin(i * 2.399) * 0.55 * side, cos(i * 2.399) * 0.55 * side, 0.15)
			trunk.tube(PackedVector3Array([middle, middle.lerp(end, 0.65), end]), _radii([0.035, 0.02, 0.003], p.trunk_width), 5)

	var leaf_count: int = 0
	for ci: int in crowns.size():
		rng.seed = p.seed_value + ci * 1009
		var count: int = p.density
		if ci == 0 and (p.form == 0 or p.form == 4):
			count = roundi(count * 1.586)
		leaf_count += count
		for j: int in count:
			var direction: Vector3 = Vector3(rng.randfn(), rng.randfn(), rng.randfn()).normalized()
			var radius: float = pow(rng.randf_range(0.30, 1.0), 0.40)
			var pos: Vector3 = crowns[ci] + direction * scales[ci] * radius
			var global_normal: Vector3 = (pos - global_center + Vector3(0, 0, 0.8)).normalized()
			var normal: Vector3 = direction.lerp(global_normal, p.normal_blend).normalized()
			var orientation: Vector3 = (normal * 0.6 + Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), rng.randf_range(-0.1, 1)) * 0.4).normalized()
			var tangent: Vector3 = orientation.cross(Vector3(0, 0, 1))
			if tangent.length_squared() < 0.0001:
				tangent = Vector3.RIGHT
			tangent = tangent.normalized()
			var bitangent: Vector3 = orientation.cross(tangent).normalized()
			var angle: float = rng.randf_range(0, TAU)
			var u: Vector3 = cos(angle) * tangent + sin(angle) * bitangent
			var v: Vector3 = orientation.cross(u)
			var length: float = p.leaf_size * rng.randf_range(0.74, 1.26)
			var width: float = length * p.leaf_width * rng.randf_range(0.82, 1.2)
			var outline: PackedVector2Array = PackedVector2Array([Vector2(-1, 0), Vector2(0, 1), Vector2(1, 0), Vector2(0, -1)])
			if p.leaf_shape == 2:
				outline = PackedVector2Array([Vector2(-1, 0), Vector2(-0.35, 0.68), Vector2(0.42, 1), Vector2(1, 0), Vector2(0.42, -1), Vector2(-0.35, -0.68)])
			elif p.leaf_shape == 1:
				outline.clear()
				for k: int in 8:
					outline.append(Vector2(cos(k * TAU / 8.0), sin(k * TAU / 8.0)))
			var polygon: PackedVector3Array = PackedVector3Array()
			for xy: Vector2 in outline:
				polygon.append(pos + u * xy.x * length + v * xy.y * width)
			leaves.polygon(polygon, normal, rng.randf_range(1.0 - p.variation, 1.0 + p.variation))

	var bounds: AABB = AABB(trunk.vertices[0], Vector3.ZERO)
	for geometry: Geometry in [trunk, leaves]:
		for vertex: Vector3 in geometry.vertices:
			bounds = bounds.expand(vertex)
	var scale: Vector3 = Vector3(p.width / maxf(0.001, bounds.size.x), p.width / maxf(0.001, bounds.size.x), p.height / maxf(0.001, bounds.size.z))
	var result: Dictionary = {"leaf_count": leaf_count, "root_radius": 0.49 * p.trunk_width * scale.x}
	for key: String in ["trunk", "leaves"]:
		var geometry: Geometry = trunk if key == "trunk" else leaves
		var ymin: float = INF
		var ymax: float = -INF
		for i: int in geometry.vertices.size():
			var vertex: Vector3 = geometry.vertices[i]
			vertex.z -= bounds.position.z
			geometry.vertices[i] = _to_godot(vertex * scale)
			geometry.normals[i] = _to_godot(geometry.normals[i] / scale).normalized()
			ymin = minf(ymin, geometry.vertices[i].y)
			ymax = maxf(ymax, geometry.vertices[i].y)
		var mesh: ArrayMesh = geometry.mesh()
		var arrays: Array = mesh.surface_get_arrays(0)
		var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
		for i: int in colors.size():
			colors[i].r = (geometry.vertices[i].y - ymin) / maxf(0.001, ymax - ymin)
		arrays[Mesh.ARRAY_COLOR] = colors
		mesh.clear_surfaces()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		result[key] = mesh
	result["triangles"] = (trunk.indices.size() + leaves.indices.size()) / 3
	return result


static func _stem(z: float, top: float, p: AnimePlantTuning) -> Vector3:
	var t: float = z / maxf(top, 0.01)
	var wind: float = 2.0 if p.form == 4 else 0.0
	return Vector3((p.lean + wind) * pow(t, 1.5) + p.twist * sin(t * TAU), p.twist * 0.55 * sin(t * PI), z)


static func _radii(values: Array, multiplier: float) -> PackedFloat32Array:
	var result: PackedFloat32Array = PackedFloat32Array()
	for value: float in values:
		result.append(value * multiplier)
	return result


static func _to_godot(v: Vector3) -> Vector3:
	return Vector3(v.x, v.z, -v.y)
