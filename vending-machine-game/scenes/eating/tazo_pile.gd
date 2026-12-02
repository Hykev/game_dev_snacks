class_name TazoPile
extends RefCounted
## Las cuentas de cómo se apilan los tazos en la bandeja, sin motor de física.
##
## Cada tazo cae y descansa sobre lo más alto que tenga debajo: el fondo de
## la bandeja, un snack o los tazos anteriores con los que se encima. Si
## queda con el centro colgando fuera del tazo que lo sostiene, se inclina
## sobre el borde de ese tazo hasta que su orilla toca lo de abajo (como un
## disco real; si su centro queda encima, se queda plano).
##
## Todo es en coordenadas de la bandeja: `spot` = (x, z) sobre el fondo,
## alturas en metros desde el fondo. Son funciones estáticas sin nodos
## (principio 5): fáciles de probar.

## Grosor del disco visible.
const THICKNESS := 0.01
# Dos tazos se enciman si sus centros están a menos de este tanto de dos
# radios (1.0 = apenas se tocan). Un poco menos para que rozarse de lado
# no levante al nuevo un centímetro entero.
const OVERLAP := 0.95
# Inclinación máxima (≈ 35°): un tazo no se queda parado de canto.
const MAX_TILT := 0.61


## Cómo queda apoyado un tazo.
class Pose:
	## Lugar (x, z) del centro sobre el fondo de la bandeja.
	var spot := Vector2.ZERO
	## Altura de la cara de abajo bajo el centro del disco.
	var base := 0.0
	## Altura de la cara de abajo si se quedara plano: donde toca primero
	## al caer (antes de inclinarse sobre el borde).
	var flat_base := 0.0
	## Inclinación en radianes y hacia dónde baja el disco (unitario, x z).
	var tilt := 0.0
	var downhill := Vector2.ZERO
	## Índice (en `below`) del tazo que lo sostiene; -1 = fondo o snack.
	var support := -1


## Pose de un tazo que cae en `spot` sobre los tazos `below` (los que ya
## estaban, en orden) y un apoyo a la altura `floor_height` (fondo o snack).
static func rest(spot: Vector2, radius: float, floor_height: float, below: Array[Pose]) -> Pose:
	var pose := Pose.new()
	pose.spot = spot
	# 1) Al caer plano, ¿qué toca primero? Lo más alto que tenga debajo.
	var flat := floor_height
	for i in below.size():
		var other := below[i]
		if spot.distance_to(other.spot) >= radius * 2.0 * OVERLAP:
			continue
		var height := top_at(other, spot, radius)
		if height > flat:
			flat = height
			pose.support = i
	pose.flat_base = flat
	pose.base = flat
	if pose.support < 0:
		return pose
	# 2) Si su centro cuelga fuera del que lo sostiene, se inclina sobre ese
	#    borde hasta que su orilla de enfrente toca lo de abajo.
	var holder := below[pose.support]
	var distance := spot.distance_to(holder.spot)
	if distance <= radius:
		return pose
	var downhill := (spot - holder.spot) / distance
	var far_edge := spot + downhill * radius
	var low := floor_height
	for other in below:
		if far_edge.distance_to(other.spot) < radius:
			low = maxf(low, top_at(other, far_edge, radius))
	if low >= flat:
		return pose
	# El punto de apoyo es el borde del que lo sostiene; de ahí a la orilla
	# de enfrente hay `distance` metros y baja (flat - low).
	pose.tilt = minf(atan((flat - low) / distance), MAX_TILT)
	pose.downhill = downhill
	# Bajo el centro (a distance - radius del borde de apoyo) ya bajó un poco.
	pose.base = flat - (distance - radius) * tan(pose.tilt)
	return pose


## Altura de la cara de arriba de `pose` en el punto `point` (si el punto
## queda fuera del disco, en la orilla más cercana a él).
static func top_at(pose: Pose, point: Vector2, radius: float) -> float:
	var offset := point - pose.spot
	if offset.length() > radius:
		offset = offset.normalized() * radius
	return pose.base + THICKNESS - offset.dot(pose.downhill) * tan(pose.tilt)


## Altura del centro del disco con su cara de abajo en `base`.
static func center_height(base: float, tilt: float) -> float:
	return base + THICKNESS * 0.5 / cos(tilt)


## Rotación del disco: primero gira `yaw` sobre sí mismo (para que no
## todos miren igual) y luego se inclina hacia `downhill`.
static func basis_for(pose: Pose, yaw: float) -> Basis:
	var flat := Basis(Vector3.UP, yaw)
	if pose.tilt <= 0.0:
		return flat
	# Girar sobre este eje inclina la cara de arriba hacia `downhill`.
	var axis := Vector3(pose.downhill.y, 0.0, -pose.downhill.x)
	return Basis(axis, pose.tilt) * flat
