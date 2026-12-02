class_name TazoTray
extends Node3D
## La bandeja de tazos de la mesa (izquierda, GDD 5.3).
##
## Muestra los tazos que esperan en la mesa (los decide GameState: la lista
## manda) como discos sólidos: cada tazo nuevo cae en un lugar al azar,
## preferentemente bajo, y descansa sobre lo que tenga debajo, inclinado si
## queda colgando de un borde (TazoPile). No usa el motor de física: los
## snacks pueden caer encima pero no los mueven, y nada tiembla.
##
## Snacks dentro de la bandeja: los tazos nuevos buscan lugares libres. Si
## la bandeja está tapada, el tazo queda encima del snack y, cuando ese
## snack se mueve o se come, cae a la bandeja (y lo que tenía encima, con él).
## Los tazos sobre un snack no son sólidos (TazoBody.on_snack): al agarrar
## el snack no lo empujan, lo atraviesan al caer.

const TAZO_BODY_SCENE := preload("res://scenes/eating/tazo_body.tscn")
# Radio del disco (debe coincidir con tazo_body.tscn).
const TAZO_RADIUS := 0.03825
# Lugares al azar que se prueban por tazo; gana el más bajo. Con pocos
# intentos el montón queda desordenado; con muchos, demasiado parejo.
const SPOT_ATTEMPTS := 6
# Altura (sobre donde toca) desde la que cae cada tazo nuevo.
const DROP_HEIGHT := 0.12
# Inclinación al azar con la que aparece en el aire (grados); al caer se
# endereza.
const AIR_TILT_DEGREES := 30.0
# Si se colocan muchos a la vez (cargar la partida, F1), uno cada tantos
# frames de física, como si alguien los fuera poniendo.
const PLACE_INTERVAL_FRAMES := 2
# Capa 1: snacks (y la mesa). Para saber si un snack tapa un lugar.
const SNACK_MASK := 1
# Altura del volumen que busca snacks sobre un lugar (desde el fondo).
const SNACK_CHECK_HEIGHT := 0.4
# Cuánto debe moverse un snack que sostiene tazos para que estos caigan.
const SUPPORT_MOVE_TOLERANCE := 0.005

## Medio interior de la bandeja (x, z): los tazos quedan completos dentro.
@export var inner_half_size := Vector2(0.15, 0.36)
## Nodo con los snacks de la mesa: al cambiar los tazos se despiertan, por
## si alguno estaba apoyado encima y ahora debe caer.
@export var snacks_root: Node3D

@onready var _tazos_root: Node3D = $Tazos

# Tazos en la bandeja, en el MISMO orden que GameState.get_table_tazos()
# (así el índice de un cuerpo es su índice en GameState).
var _bodies: Array[TazoBody] = []
# Tazos ya creados que esperan su turno para colocarse (fuera del árbol).
var _place_queue: Array[TazoBody] = []
var _is_placing := false


func _ready() -> void:
	EventBus.table_tazos_changed.connect(_sync)
	# Solo hace falta revisar cada frame si hay tazos encima de snacks.
	set_physics_process(false)
	_sync()


## Índice en GameState del tazo `body` (-1 si no es de esta bandeja o aún
## no se coloca). Lo usa la mesa para abrir su carta.
func index_of(body: TazoBody) -> int:
	return _bodies.find(body)


## Hace que los tazos coincidan con GameState: los que ya no están
## (coleccionados, empacados, reciclados, otra partida) se borran y los
## nuevos se ponen en fila para colocarse. Nunca cada frame.
func _sync() -> void:
	var entries := GameState.get_table_tazos()
	var removed := false
	# Recorrer ambas listas a la par: si el cuerpo i no coincide con la
	# entrada i, ese tazo salió de la mesa.
	var i := 0
	while i < _bodies.size():
		if i < entries.size() and _bodies[i].tazo_id == entries[i]["tazo_id"]:
			i += 1
		else:
			_remove_body(i)
			removed = true
	# Lo que quedó encima de un tazo que se fue, baja.
	if removed:
		_relayout()
	for j in range(_bodies.size(), entries.size()):
		var body := TAZO_BODY_SCENE.instantiate() as TazoBody
		body.show_tazo(Database.get_tazo(entries[j]["tazo_id"]))
		_bodies.append(body)
		_place_queue.append(body)
	if not _place_queue.is_empty() and not _is_placing:
		_place_queued()


## Borra el cuerpo `index`. Si aún esperaba su turno, nunca entró al árbol:
## se libera directo.
func _remove_body(index: int) -> void:
	var body := _bodies[index]
	_bodies.remove_at(index)
	_place_queue.erase(body)
	if body.is_inside_tree():
		body.queue_free()
	else:
		body.free()


## Coloca los tazos de la fila de uno en uno. Es una corrutina: `await`
## espera sin bloquear el juego. Coloca dentro del frame de física porque
## pregunta al motor de física si hay snacks en la bandeja.
func _place_queued() -> void:
	_is_placing = true
	while not _place_queue.is_empty():
		await get_tree().physics_frame
		# Si la escena se recargó mientras esperaba (nueva partida, cargar),
		# esta bandeja ya salió del árbol (_exit_tree liberó la fila).
		if not is_inside_tree():
			return
		_place(_place_queue.pop_front())
		for frame in PLACE_INTERVAL_FRAMES - 1:
			await get_tree().physics_frame
			if not is_inside_tree():
				return
	_is_placing = false


## Al salir del árbol: los tazos de la fila nunca entraron, nadie más los
## liberaría.
func _exit_tree() -> void:
	for body in _place_queue:
		body.free()
	_place_queue.clear()
	_is_placing = false


## Suelta un tazo en la bandeja: elige su lugar, calcula cómo queda
## apoyado y lo deja caer desde un poco arriba, girado al azar.
func _place(body: TazoBody) -> void:
	_tazos_root.add_child(body)
	_choose_spot(body)
	_settle(body, _placed_before(body))
	body.yaw = randf() * TAU
	var air_axis := Vector3(randf_range(-1.0, 1.0), 0.0, randf_range(-1.0, 1.0)).normalized()
	if air_axis == Vector3.ZERO:
		air_axis = Vector3.RIGHT
	var air_tilt := deg_to_rad(randf_range(-AIR_TILT_DEGREES, AIR_TILT_DEGREES))
	body.quaternion = Quaternion(Basis(air_axis, air_tilt) * Basis(Vector3.UP, body.yaw))
	var start_height := TazoPile.center_height(body.pose.flat_base, 0.0) + DROP_HEIGHT
	body.position = Vector3(body.pose.spot.x, start_height, body.pose.spot.y)
	body.fall_to_pose()
	if body.support_snack != null:
		set_physics_process(true)


## Elige el lugar del tazo: prueba SPOT_ATTEMPTS lugares al azar sin snacks
## encima y se queda con el más bajo (así primero se extiende y luego se
## apila). Si todos estaban tapados por snacks, queda encima de uno y
## recuerda dónde estaba ese snack, para caer si se mueve.
func _choose_spot(body: TazoBody) -> void:
	var best_spot := Vector2.ZERO
	var best_height := INF
	var covering_snack: SnackBody = null
	var covered_spot := Vector2.ZERO
	for attempt in SPOT_ATTEMPTS:
		var spot := Vector2(
			randf_range(-inner_half_size.x + TAZO_RADIUS, inner_half_size.x - TAZO_RADIUS),
			randf_range(-inner_half_size.y + TAZO_RADIUS, inner_half_size.y - TAZO_RADIUS))
		var snack := _snack_over(spot)
		if snack != null:
			covering_snack = snack
			covered_spot = spot
			continue
		var height := _rest(body, spot, _placed_before(body)).base
		if height < best_height:
			best_height = height
			best_spot = spot
	if best_height < INF:
		body.pose.spot = best_spot
		return
	body.pose.spot = covered_spot
	body.support_snack = covering_snack
	body.support_snack_position = covering_snack.global_position
	body.support_height = _snack_top(covering_snack, covered_spot)


## Tazos ya colocados antes que `body` (los de antes en la lista).
func _placed_before(body: TazoBody) -> Array[TazoBody]:
	var placed: Array[TazoBody] = []
	for other in _bodies:
		if other == body:
			break
		if other.is_inside_tree():
			placed.append(other)
	return placed


## Cómo quedaría `body` en `spot` sobre los tazos `below` (colocados antes
## que él) y su apoyo (fondo o snack). No cambia nada.
func _rest(body: TazoBody, spot: Vector2, below: Array[TazoBody]) -> TazoPile.Pose:
	var poses: Array[TazoPile.Pose] = []
	for other in below:
		poses.append(other.pose)
	var floor_height := body.support_height if body.support_snack != null else 0.0
	return TazoPile.rest(spot, TAZO_RADIUS, floor_height, poses)


## Le pone a `body` su pose en su lugar actual y anota si queda, aunque sea
## sobre otros tazos, encima de un snack (entonces no es sólido).
func _settle(body: TazoBody, below: Array[TazoBody]) -> void:
	body.pose = _rest(body, body.pose.spot, below)
	if body.pose.support < 0:
		body.on_snack = body.support_snack != null
	else:
		body.on_snack = below[body.pose.support].on_snack


## Recalcula cómo queda cada tazo en orden (cada uno sobre los de antes) y
## hace caer a los que perdieron lo que tenían debajo: al quitar un tazo de
## en medio o al moverse el snack que sostenía alguno.
func _relayout() -> void:
	var placed: Array[TazoBody] = []
	for body in _bodies:
		if not body.is_inside_tree():
			continue
		var old_pose := body.pose
		_settle(body, placed)
		if absf(body.pose.base - old_pose.base) > 0.0005 or absf(body.pose.tilt - old_pose.tilt) > 0.01:
			body.fall_to_pose()
		placed.append(body)
	_wake_snacks()


## Solo corre mientras haya tazos encima de snacks: si ese snack se movió o
## ya no existe (se comió), el tazo cae a la bandeja.
func _physics_process(_delta: float) -> void:
	var fell := false
	var still_supported := false
	for body in _bodies:
		if body.support_snack == null:
			continue
		var snack := body.support_snack
		if not is_instance_valid(snack) or snack.is_queued_for_deletion() \
				or snack.global_position.distance_to(body.support_snack_position) > SUPPORT_MOVE_TOLERANCE:
			body.support_snack = null
			fell = true
		else:
			still_supported = true
	if fell:
		_relayout()
	if not still_supported:
		set_physics_process(false)


## ¿Hay un snack sobre el lugar `spot`? Busca en un cilindro del tamaño del
## tazo, desde un poco arriba del fondo (para no tocar la mesa) hacia arriba.
## Así tampoco se coloca un tazo debajo de un snack apoyado en el montón.
func _snack_over(spot: Vector2) -> SnackBody:
	var shape := CylinderShape3D.new()
	shape.radius = TAZO_RADIUS
	shape.height = SNACK_CHECK_HEIGHT
	var params := PhysicsShapeQueryParameters3D.new()
	params.shape = shape
	params.collision_mask = SNACK_MASK
	var center := Vector3(spot.x, 0.012 + SNACK_CHECK_HEIGHT * 0.5, spot.y)
	params.transform = Transform3D(global_basis, to_global(center))
	for hit in get_world_3d().direct_space_state.intersect_shape(params, 8):
		var snack := hit["collider"] as SnackBody
		if snack != null:
			return snack
	return null


## Altura (desde el fondo) de la cara de arriba de `snack` sobre `spot`.
func _snack_top(snack: SnackBody, spot: Vector2) -> float:
	var query := PhysicsRayQueryParameters3D.create(
		to_global(Vector3(spot.x, SNACK_CHECK_HEIGHT + 0.1, spot.y)),
		to_global(Vector3(spot.x, 0.0, spot.y)), SNACK_MASK)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.get("collider") == snack:
		return to_local(hit["position"]).y
	# El snack tapa el disco pero no su centro: se usa la altura del snack.
	return to_local(snack.global_position).y


## Despierta los snacks de la mesa: si alguno estaba apoyado sobre tazos que
## bajaron o se quitaron, así cae (dormido no se enteraría).
func _wake_snacks() -> void:
	if snacks_root == null:
		return
	for child in snacks_root.get_children():
		var snack := child as RigidBody3D
		if snack != null:
			snack.sleeping = false
