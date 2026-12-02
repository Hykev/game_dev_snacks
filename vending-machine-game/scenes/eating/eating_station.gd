class_name EatingStation
extends Node3D
## La mesa + sofá donde se comen los snacks (GDD 5.3).
##
## - Sentarse: al usarla, anuncia por EventBus que el jugador quiere sentarse
##   y le pasa su cámara fija. El jugador decide cómo cambiar de modo.
## - Zonas: comer (derecha) y tazos (izquierda) brillan bajo el cursor.
## - Colocar: con slot_1…slot_3 saca un snack del inventario (pidiéndoselo a
##   GameState) y lo deja caer con física en la zona de comer.
## - Agarrar (grab) y abrir (interact) el snack agarrado o señalado; comer
##   (eat) solo el que se sostiene. El movimiento lo hace el GrabController.
## - Recoger: un snack que cae fuera de la mesa se puede recoger caminando y
##   vuelve a la zona de comer. TableSurface avisa cuándo sale o entra.
## - Tazos: al terminar un snack le pide a GameState que tire el premio. Los
##   tazos que esperan caen con física en la bandeja de tazos (izquierda) y
##   se pueden empujar con los snacks; paredes invisibles los mantienen
##   dentro. Con la bandeja llena (GameState.MAX_TABLE_TAZOS) no se abren
##   más snacks.
##
## Solo procesa entrada y cursor mientras el jugador está sentado.

# Escena del snack físico. preload la carga al compilar el script, no a
# mitad del juego (principio 8).
const SNACK_BODY_SCENE := preload("res://scenes/eating/snack_body.tscn")
const TAZO_BODY_SCENE := preload("res://scenes/eating/tazo_body.tscn")
# Capa de física «tazos» (capa 4 = valor 8): el cursor los señala sin
# estorbar al agarrar snacks (que buscan en la capa 1).
const TAZO_PICK_MASK := 8
const TAZO_PICK_RAY_LENGTH := 3.0
# Medio interior de la bandeja de tazos (x, z) en metros; debe coincidir con
# las paredes de TazoTray en la escena. Los tazos caen dentro, lejos del borde.
const TAZO_TRAY_HALF_SIZE := Vector2(0.31, 0.36)
const TAZO_RADIUS := 0.06
# Altura desde la que cae cada tazo.
const TAZO_DROP_HEIGHT := 0.3
# Si caen muchos a la vez (al cargar la partida, F1), se sueltan de uno en
# uno cada tantos frames de física: si caían todos juntos desde alturas
# distintas, chocaban de canto en el aire y algunos quedaban atravesados.
const TAZO_DROP_INTERVAL_FRAMES := 3
# Snacks ABIERTOS a la vez sobre la mesa (GDD 5.3). Los que se cayeron al
# piso o están en el inventario no cuentan. Lo subirá «Mesa Extensible».
# No hay límite de snacks colocados: tirarlos de la mesa es parte del chiste.
const MAX_OPEN_SNACKS := 2
# Altura (sobre la zona) desde la que caen los snacks al colocarlos.
const DROP_HEIGHT := 0.35
# Acciones del Input Map para cada espacio del inventario.
const SLOT_ACTIONS: Array[StringName] = [&"slot_1", &"slot_2", &"slot_3"]

@onready var _seat_interactable: Interactable = %SeatInteractable
@onready var _view_camera: Camera3D = %ViewCamera
# Dónde queda el jugador al levantarse (siempre el mismo lugar).
@onready var _stand_point: Marker3D = %StandPoint
@onready var _grab_controller: GrabController = %GrabController
@onready var _eat_zone: TableZone = %EatZone
@onready var _tazo_zone: TableZone = %TazoZone
@onready var _snacks_root: Node3D = %Snacks
@onready var _tazo_tray: Node3D = %TazoTray
@onready var _tazos_root: Node3D = %Tazos
# Volumen del interior de la bandeja de tazos: red de seguridad por si un
# tazo se sale de algún modo (aplastado contra la mesa, empujón raro).
@onready var _tazo_tray_inside: Area3D = %Inside
# Volumen sobre la mesa: sus señales dicen si un snack está encima o se cayó.
@onready var _table_surface: Area3D = %TableSurface

var _is_active := false
var _hovered_zone: TableZone = null
var _hovered_snack: SnackBody = null
# Tazos físicos en la bandeja, en el MISMO orden que GameState.get_table_tazos()
# (así el índice de un cuerpo es su índice en GameState).
var _tazo_bodies: Array[TazoBody] = []
# Tazo bajo el cursor (null si ninguno).
var _hovered_tazo: TazoBody = null
# Tazos ya creados que esperan su turno para caer (todavía fuera del árbol).
var _drop_queue: Array[TazoBody] = []
var _is_dropping := false
# Mientras la carta de un tazo está abierta, la mesa no acepta entrada
# (para no agarrar ni comer "a través" de la carta).
var _is_card_open := false


func _ready() -> void:
	_seat_interactable.interacted.connect(_on_seat_interacted)
	EventBus.shipping_changed.connect(_refresh_seat_prompt)
	_refresh_seat_prompt()
	EventBus.player_mode_changed.connect(_on_player_mode_changed)
	_table_surface.body_entered.connect(_on_table_surface_body_changed.bind(true))
	_table_surface.body_exited.connect(_on_table_surface_body_changed.bind(false))
	EventBus.table_tazos_changed.connect(_sync_tazo_bodies)
	_tazo_tray_inside.body_exited.connect(_on_tazo_left_tray)
	EventBus.tazo_card_closed.connect(func() -> void: _is_card_open = false)
	EventBus.save_requested.connect(_on_save_requested)
	# Si se cargó una partida, recrear los snacks que estaban sueltos.
	_restore_loose_snacks()
	# Los tazos que había en la mesa vuelven a caer (no se guardan posiciones).
	_sync_tazo_bodies()
	# Sin jugador sentado no hay nada que calcular cada frame.
	set_physics_process(false)


## Hace que los tazos físicos coincidan con GameState (la lista manda):
## los que ya no están (coleccionados, empacados, reciclados, otra partida)
## se borran y los nuevos caen en la bandeja. Se llama al iniciar y con
## cada table_tazos_changed, nunca cada frame.
func _sync_tazo_bodies() -> void:
	var entries := GameState.get_table_tazos()
	# Recorrer ambas listas a la par: si el cuerpo i no coincide con la
	# entrada i, ese tazo salió de la mesa.
	var i := 0
	while i < _tazo_bodies.size():
		if i < entries.size() and _tazo_bodies[i].tazo_id == entries[i]["tazo_id"]:
			i += 1
		else:
			_remove_tazo_body(i)
	# Lo que falta son tazos nuevos: caen en la bandeja.
	for j in range(_tazo_bodies.size(), entries.size()):
		_drop_tazo(Database.get_tazo(entries[j]["tazo_id"]))
	# Los tazos cambiaron: el resaltado anterior ya no aplica.
	_set_hovered_tazo(null)


## Borra el cuerpo `index` (su tazo ya no está en la mesa). Si aún
## esperaba su turno para caer, nunca entró al árbol: se libera directo.
func _remove_tazo_body(index: int) -> void:
	var body := _tazo_bodies[index]
	_tazo_bodies.remove_at(index)
	_drop_queue.erase(body)
	if body.is_inside_tree():
		body.queue_free()
	else:
		body.free()


## Crea un tazo físico y lo pone en la fila para caer. Ya cuenta en
## _tazo_bodies (el orden debe coincidir con GameState) aunque no haya caído.
func _drop_tazo(tazo: TazoData) -> void:
	var body := TAZO_BODY_SCENE.instantiate() as TazoBody
	body.show_tazo(tazo)
	_tazo_bodies.append(body)
	_drop_queue.append(body)
	if not _is_dropping:
		_release_drop_queue()


## Suelta los tazos de la fila de uno en uno, cada TAZO_DROP_INTERVAL_FRAMES
## frames de física. Es una corrutina: `await` espera sin bloquear el juego.
func _release_drop_queue() -> void:
	_is_dropping = true
	while not _drop_queue.is_empty():
		var body: TazoBody = _drop_queue.pop_front()
		_tazos_root.add_child(body)
		_place_tazo_above_tray(body)
		for frame in TAZO_DROP_INTERVAL_FRAMES:
			await get_tree().physics_frame
			# Si la escena se recargó mientras esperaba (nueva partida,
			# cargar), esta mesa ya salió del árbol: no hay nada más que soltar
			# (_exit_tree ya liberó los que esperaban).
			if not is_inside_tree():
				return
	_is_dropping = false


## Al salir del árbol (recargar la escena): los tazos que esperaban su turno
## nunca entraron al árbol, así que nadie más los liberaría.
func _exit_tree() -> void:
	for body in _drop_queue:
		body.free()
	_drop_queue.clear()
	_is_dropping = false


## Pone el tazo sobre un punto al azar de la bandeja, un poco inclinado
## para que caiga girando y se apile de forma natural.
func _place_tazo_above_tray(body: TazoBody) -> void:
	var margin := TAZO_RADIUS + 0.01
	var local := Vector3(
		randf_range(-TAZO_TRAY_HALF_SIZE.x + margin, TAZO_TRAY_HALF_SIZE.x - margin),
		TAZO_DROP_HEIGHT,
		randf_range(-TAZO_TRAY_HALF_SIZE.y + margin, TAZO_TRAY_HALF_SIZE.y - margin))
	body.global_position = _tazo_tray.to_global(local)
	body.rotation = Vector3(randf_range(-0.4, 0.4), randf() * TAU, randf_range(-0.4, 0.4))
	body.linear_velocity = Vector3.ZERO
	body.angular_velocity = Vector3.ZERO


## Un tazo salió del interior de la bandeja (no debería: las paredes lo
## impiden, pero un snack puede aplastarlo contra la mesa). Vuelve a caer
## desde arriba. Se aplaza porque no se puede mover un cuerpo mientras la
## física avisa de sus choques.
func _on_tazo_left_tray(body: Node3D) -> void:
	var tazo := body as TazoBody
	# Al borrar un tazo (coleccionado, reciclado) también «sale»: se ignora.
	if tazo == null or tazo.is_queued_for_deletion() or not tazo.is_inside_tree():
		return
	_place_tazo_above_tray.call_deferred(tazo)


## Un cuerpo entró o salió del volumen sobre la mesa. Solo nos importan los
## snacks: fuera de la mesa se pueden recoger caminando.
func _on_table_surface_body_changed(body: Node3D, on_table: bool) -> void:
	var snack_body := body as SnackBody
	# Un snack recién terminado también "sale" al borrarse: lo ignoramos.
	if snack_body == null or snack_body.is_queued_for_deletion():
		return
	snack_body.set_on_table(on_table)


## Recogieron un snack del piso: vuelve al inventario (se le PIDE a
## GameState). Cerrado se apila normal; abierto ocupa un espacio completo y
## conserva sus bocados. Si no hay lugar, se queda en el piso.
func _on_snack_pickup_requested(body: SnackBody) -> void:
	var stored: bool
	if body.is_open:
		stored = GameState.add_opened_snack(body.snack.id, body.bites_left)
	else:
		stored = GameState.add_snack(body.snack.id)
	if stored:
		body.queue_free()


## Si el jugador trae la caja de envío, la primera E la deja junto a la
## mesa; la siguiente ya lo sienta. Así no hay que sentarse para devolverla.
func _on_seat_interacted(_by: Node) -> void:
	if GameState.get_box_location() == GameState.BoxLocation.INVENTORY:
		GameState.put_box_on_table()
		return
	EventBus.table_sit_requested.emit(_view_camera, _stand_point)


# El texto de la E cambia según si el jugador trae la caja.
func _refresh_seat_prompt() -> void:
	if GameState.get_box_location() == GameState.BoxLocation.INVENTORY:
		_seat_interactable.prompt_text = tr("Dejar caja")
	else:
		_seat_interactable.prompt_text = tr("Sentarse")


func _on_player_mode_changed(mode: int) -> void:
	_is_active = mode == Player.Mode.TABLE
	set_physics_process(_is_active)
	if not _is_active:
		# Al levantarse se suelta lo agarrado y se apagan los resaltados.
		_grab_controller.release()
		_set_hovered_zone(null)
		_set_hovered_snack(null)
		_set_hovered_tazo(null)


func _physics_process(_delta: float) -> void:
	# Qué zona y qué snack están bajo el cursor. Se revisa cada frame porque
	# el cursor puede moverse sin eventos (con control, el stick lo mueve).
	var point: Variant = _grab_controller.get_cursor_table_point()
	var zone: TableZone = null
	if point != null:
		for candidate: TableZone in [_eat_zone, _tazo_zone]:
			if candidate.contains_global_point(point):
				zone = candidate
				break
	_set_hovered_zone(zone)
	_set_hovered_snack(_grab_controller.get_snack_under_cursor())
	# Tazo bajo el cursor (rayo solo en la capa «tazos»). Si el cursor está
	# sobre un snack o se sostiene uno, el snack gana.
	var tazo: TazoBody = null
	if _hovered_snack == null and _grab_controller.held_body == null:
		var hit := ScreenCursor.pick(_view_camera, TAZO_PICK_MASK, TAZO_PICK_RAY_LENGTH)
		tazo = hit.get("collider") as TazoBody
	_set_hovered_tazo(tazo)


func _set_hovered_tazo(body: TazoBody) -> void:
	if body == _hovered_tazo:
		return
	# Un tazo que se acaba de borrar ya no se puede apagar (no existe).
	if is_instance_valid(_hovered_tazo):
		_hovered_tazo.set_hovered(false)
	_hovered_tazo = body
	if body != null:
		body.set_hovered(true)


func _set_hovered_zone(zone: TableZone) -> void:
	if zone == _hovered_zone:
		return
	if _hovered_zone != null:
		_hovered_zone.set_highlighted(false)
	_hovered_zone = zone
	if zone != null:
		zone.set_highlighted(true)


func _set_hovered_snack(body: SnackBody) -> void:
	if body == _hovered_snack:
		return
	if is_instance_valid(_hovered_snack):
		_hovered_snack.set_hovered(false)
	_hovered_snack = body
	if body != null:
		body.set_hovered(true)


func _unhandled_input(event: InputEvent) -> void:
	if not _is_active or _is_card_open:
		return
	for i in SLOT_ACTIONS.size():
		if event.is_action_pressed(SLOT_ACTIONS[i]):
			# La caja de envío vuelve a su lugar junto a la mesa; un snack cae
			# en la zona de comer.
			if GameState.is_slot_box(i):
				GameState.put_box_on_table()
			else:
				_place_snack_from_slot(i)
			get_viewport().set_input_as_handled()
			return

	if event.is_action_pressed("grab"):
		if _hovered_snack != null:
			_grab_controller.start_grab(_hovered_snack)
		elif is_instance_valid(_hovered_tazo):
			# Clic sobre un tazo: la UI muestra su carta. TEMPORAL: llegará el
			# carrusel de tazos y los detalles se verán solo desde ahí.
			_is_card_open = true
			EventBus.tazo_card_requested.emit(_tazo_bodies.find(_hovered_tazo))
	elif event.is_action_released("grab"):
		_grab_controller.release()
	elif event.is_action_pressed("interact"):
		_open_snack(_get_target_snack())
	elif event.is_action_pressed("eat"):
		_eat_from(_get_eat_target())
	else:
		return
	get_viewport().set_input_as_handled()


## Saca un snack del espacio `slot_index` y lo suelta en la zona de comer.
## Si viene abierto, primero revisa el límite de abiertos en la mesa, para
## no sacarlo del inventario y luego no poder ponerlo.
func _place_snack_from_slot(slot_index: int) -> void:
	if GameState.is_slot_opened(slot_index) and _get_open_snacks().size() >= MAX_OPEN_SNACKS:
		return
	var taken := GameState.take_snack(slot_index)
	if taken.is_empty():
		return
	_spawn_snack(taken["snack_id"], taken["bites_left"], DROP_HEIGHT)


## Crea un snack físico que cae sobre la zona de comer desde `height`.
## `bites_left` = -1 para uno cerrado; si no, llega abierto con esos bocados.
func _spawn_snack(snack_id: StringName, bites_left: int, height: float) -> void:
	var body := SNACK_BODY_SCENE.instantiate() as SnackBody
	body.snack = Database.get_snack(snack_id)
	body.pickup_requested.connect(_on_snack_pickup_requested.bind(body))
	_snacks_root.add_child(body)
	if bites_left >= 0:
		body.open(bites_left)
	body.global_position = _eat_zone.get_drop_point(height)
	# Un giro al azar para que no caigan todos iguales.
	body.rotation.y = randf() * TAU


## Antes de guardar: entregar a GameState los snacks sueltos (mesa o piso)
## como datos, porque el guardado no guarda objetos físicos.
func _on_save_requested() -> void:
	var loose: Array[Dictionary] = []
	for child in _snacks_root.get_children():
		var body := child as SnackBody
		if body == null or body.is_queued_for_deletion():
			continue
		loose.append({
			"snack_id": body.snack.id,
			"bites_left": body.bites_left if body.is_open else -1,
		})
	GameState.set_loose_snacks(loose)


## Al cargar una partida: los snacks que estaban sueltos vuelven a caer
## sobre la mesa (cada uno un poco más alto para que no choquen al nacer).
func _restore_loose_snacks() -> void:
	var loose := GameState.take_loose_snacks()
	for i in loose.size():
		_spawn_snack(loose[i]["snack_id"], loose[i]["bites_left"], DROP_HEIGHT + i * 0.1)


## El snack sobre el que actúan E y Espacio: el agarrado o, si no, el señalado.
func _get_target_snack() -> SnackBody:
	var held := _grab_controller.held_body
	if is_instance_valid(held):
		return held
	return _hovered_snack


## Para comer: SOLO el snack que se sostiene, y solo si está abierto.
## Señalarlo no basta (decisión de diseño: comer es "llevarlo a la boca").
func _get_eat_target() -> SnackBody:
	var held := _grab_controller.held_body
	if is_instance_valid(held) and held.is_open:
		return held
	return null


## Snacks abiertos que están SOBRE la mesa (los del piso no cuentan para
## el límite de abiertos).
func _get_open_snacks() -> Array[SnackBody]:
	var result: Array[SnackBody] = []
	for child in _snacks_root.get_children():
		var body := child as SnackBody
		# queue_free() borra al final del frame: un snack recién terminado
		# sigue en el árbol unos instantes y no debe contar como abierto.
		if body != null and body.is_open and body.is_on_table \
				and not body.is_queued_for_deletion():
			result.append(body)
	return result


func _open_snack(body: SnackBody) -> void:
	if body == null or body.is_open:
		return
	# GDD 5.3: máximo de snacks abiertos a la vez (mejorable).
	if _get_open_snacks().size() >= MAX_OPEN_SNACKS:
		return
	# Cada snack abierto dará un tazo: no se abre si ya no cabrían todos en
	# la bandeja. Cuentan también los abiertos que se cayeron al piso.
	if not GameState.can_open_snack(_count_open_snack_bodies()):
		EventBus.notification_requested.emit(tr("La bandeja de tazos está llena (%d). Colecciona, empaca o recicla alguno.") % GameState.MAX_TABLE_TAZOS)
		return
	body.open()
	EventBus.snack_opened.emit(body.snack.id)


## Snacks abiertos en la mesa o en el piso (todos darán un tazo al terminarse).
func _count_open_snack_bodies() -> int:
	var count := 0
	for child in _snacks_root.get_children():
		var body := child as SnackBody
		if body != null and body.is_open and not body.is_queued_for_deletion():
			count += 1
	return count


func _eat_from(body: SnackBody) -> void:
	if body == null:
		return
	# GDD 5.4: con la llenura al tope no se puede comer; hay que ir al baño.
	if not GameState.can_eat():
		EventBus.notification_requested.emit(tr("Ya no me cabe ni un chisme. Necesito ir al baño."))
		return
	GameState.add_fullness(body.snack.fullness_per_bite)
	var finished := body.take_bite()
	EventBus.snack_bitten.emit(body.snack.id, body.bites_left)
	if finished:
		EventBus.snack_finished.emit(body.snack.id)
		# El premio lo decide GameState (con LootSystem); la mesa solo pide.
		GameState.resolve_finished_snack(body.snack.id)
		if _grab_controller.held_body == body:
			_grab_controller.release()
		if _hovered_snack == body:
			_hovered_snack = null
		body.queue_free()
