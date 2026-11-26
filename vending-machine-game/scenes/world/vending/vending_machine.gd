extends StaticBody3D
## La máquina expendedora 3D, InfiniteVM3000 (GDD 5.1). Se compra sobre el
## modelo, sin ventanas 2D:
##   1. E frente a ella → modo MÁQUINA: cámara fija al frente, ratón libre.
##      Q para alejarse.
##   2. Cursor sobre una casilla → contorno. Clic izquierdo la agrega al
##      carrito; clic derecho quita una.
##   3. La pantalla grande (LCD) muestra la lista del carrito y el total.
##   4. Teclado (A–E, 0–9, borrar): un clic en él hace zoom; ya de cerca,
##      las teclas escriben en la pantalla chica. Q o un clic fuera del
##      teclado vuelve al frente.
##   5. OK (se puede presionar también desde el frente):
##      - sin código: paga el carrito;
##      - con una casilla («A1»): la agrega al carrito y paga;
##      - con un código secreto: muestra su mensaje (GDD 13).
##      Lo que no alcanza se queda en el carrito.
##
## La máquina no guarda estado: el carrito, el stock y el dinero viven en
## GameState. Aquí solo se ve qué señala el cursor, se piden cambios y se
## redibuja con las señales (principios 2 y 4).
##
## Pendiente (paso 3): bandeja con su propia vista (ratón abajo).

## Vistas de la cámara. Cada una es un Marker3D en la escena.
enum View { FRONT, KEYPAD }

# Rejilla de casillas (GDD 5.1): 4 columnas × 5 filas, A1…E4.
const GRID_COLUMNS := 4
const GRID_ROWS := 5
const ROW_LETTERS := "ABCDE"
# Teclas del teclado, fila por fila, desde KeyGrid hacia la derecha y abajo.
# "<" = borrar; "" = hueco. OK no está aquí: es un nodo propio de la escena
# (más ancho, en la última fila).
const KEYPAD_LAYOUT: Array[Array] = [
	["A", "1", "2", "3"],
	["B", "4", "5", "6"],
	["C", "7", "8", "9"],
	["D", "<", "0", ""],
	["E"],
]
const BACKSPACE_SYMBOL := "<"
# Largo máximo de lo que se teclea (los códigos secretos pueden ser largos).
const CODE_MAX_LENGTH := 8
# Capa de física «machine_controls» (capa 3 = valor 4): casillas y botones.
const CONTROLS_LAYER_MASK := 4
const PICK_RAY_LENGTH := 3.0
# Segundos que dura un aviso en las pantallas (tiempo real, no de juego: es
# solo para que el jugador alcance a leerlo).
const MESSAGE_SECONDS := 2.5
# Duración del movimiento de cámara entre vistas.
const VIEW_TRANSITION_SECONDS := 0.3
const SLOT_SCENE := preload("res://scenes/world/vending/machine_slot.tscn")
const KEY_SCENE := preload("res://scenes/world/vending/machine_key.tscn")

## Distancia entre casillas: (columnas, filas) en metros. La casilla A1 va
## donde está el nodo SlotGrid; las demás se acomodan a la derecha y abajo.
@export var slot_spacing := Vector2(0.17, 0.24)
## Distancia entre teclas: (columnas, filas). La primera va en KeyGrid.
@export var key_spacing := Vector2(0.085, 0.06)

@onready var _interactable: Interactable = $Interactable
@onready var _view_camera: Camera3D = %ViewCamera
@onready var _stand_point: Marker3D = %StandPoint
@onready var _slot_grid: Node3D = %SlotGrid
@onready var _key_grid: Node3D = %KeyGrid
@onready var _cart_label: Label3D = %CartLabel
@onready var _code_label: Label3D = %CodeLabel
@onready var _view_markers: Dictionary[View, Marker3D] = {
	View.FRONT: %FrontView,
	View.KEYPAD: %KeypadView,
}

# Casillas por código ("A1" → su MachineSlot).
var _slots: Dictionary[String, MachineSlot] = {}
# ¿El jugador está usando la máquina? Solo entonces se lee el cursor.
var _is_active := false
var _view := View.FRONT
var _camera_tween: Tween
# Lo que señala el cursor: un MachineSlot, un MachineButton o null.
var _hovered: Node3D = null
# Lo tecleado hasta ahora en el teclado (ej. "A1").
var _typed := ""
# Avisos temporales en la pantalla grande y en la chica. Cada aviso nuevo
# sube su número para que el temporizador de uno viejo no borre el nuevo.
var _message := ""
var _message_serial := 0
var _code_message := ""
var _code_message_serial := 0


func _ready() -> void:
	_interactable.interacted.connect(_on_interacted)
	EventBus.player_mode_changed.connect(_on_player_mode_changed)
	EventBus.machine_stock_changed.connect(_refresh_all)
	EventBus.cart_changed.connect(_refresh_screen)
	EventBus.money_changed.connect(func(_amount: int) -> void: _refresh_screen())
	_build_slots()
	_build_keypad()
	_refresh_all()
	_refresh_code_screen()
	# Sin jugador frente a la máquina no hay nada que calcular cada frame.
	set_physics_process(false)


# Crea las 20 casillas y pone cada snack en la suya según su slot_code
# (dato del .tres: agregar un snack no requiere tocar esta escena).
func _build_slots() -> void:
	var snacks_by_code: Dictionary[String, SnackData] = {}
	for snack: SnackData in Database.get_all_snacks():
		snacks_by_code[snack.slot_code] = snack
	for row in GRID_ROWS:
		for column in GRID_COLUMNS:
			var code := "%s%d" % [ROW_LETTERS[row], column + 1]
			var slot := SLOT_SCENE.instantiate() as MachineSlot
			slot.position = Vector3(column * slot_spacing.x, -row * slot_spacing.y, 0.0)
			_slot_grid.add_child(slot)
			slot.setup(code, snacks_by_code.get(code))
			_slots[code] = slot
	for code: String in snacks_by_code:
		if not _slots.has(code):
			push_warning("Máquina: el snack '%s' tiene una casilla que no existe (%s)" % [snacks_by_code[code].id, code])


# Crea las teclas según KEYPAD_LAYOUT.
func _build_keypad() -> void:
	for row in KEYPAD_LAYOUT.size():
		var keys: Array = KEYPAD_LAYOUT[row]
		for column in keys.size():
			var symbol: String = keys[column]
			if symbol == "":
				continue
			var key := KEY_SCENE.instantiate() as MachineButton
			if symbol == BACKSPACE_SYMBOL:
				key.action = &"backspace"
			else:
				key.action = &"type"
			key.symbol = symbol
			key.position = Vector3(column * key_spacing.x, -row * key_spacing.y, 0.0)
			_key_grid.add_child(key)


func _on_interacted(_by: Node) -> void:
	_set_view(View.FRONT, false)
	EventBus.machine_view_requested.emit(_view_camera, _stand_point)


func _on_player_mode_changed(mode: int) -> void:
	_is_active = mode == Player.Mode.MACHINE
	set_physics_process(_is_active)
	if not _is_active:
		_set_hovered(null)
		_set_view(View.FRONT, false)
		_typed = ""
		_refresh_code_screen()


# --- Vistas de cámara ---

## Lleva la cámara a la vista `view` (con animación si `animate`).
func _set_view(view: View, animate: bool = true) -> void:
	_view = view
	EventBus.machine_view_changed.emit(view != View.FRONT)
	var target := _view_markers[view].global_transform
	if _camera_tween != null and _camera_tween.is_valid():
		_camera_tween.kill()
	if not animate:
		_view_camera.global_transform = target
		return
	_camera_tween = create_tween()
	_camera_tween.tween_property(_view_camera, "global_transform", target, VIEW_TRANSITION_SECONDS) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


## Q con el teclado de cerca vuelve al frente en vez de alejarse de la
## máquina. Va en _input (antes que _unhandled_input) para ganarle al
## jugador, que con Q en modo MÁQUINA se aleja.
func _input(event: InputEvent) -> void:
	if _is_active and _view != View.FRONT and event.is_action_pressed("stand_up"):
		_set_view(View.FRONT)
		get_viewport().set_input_as_handled()


# --- Cursor ---

func _physics_process(_delta: float) -> void:
	var hit := ScreenCursor.pick(_view_camera, CONTROLS_LAYER_MASK, PICK_RAY_LENGTH)
	var target := hit.get("collider") as Node3D
	if not (target is MachineSlot or target is MachineButton):
		target = null
	_set_hovered(target)


func _set_hovered(target: Node3D) -> void:
	if target == _hovered:
		return
	if is_instance_valid(_hovered):
		_hovered.call("set_hovered", false)
	_hovered = target
	if _hovered != null:
		_hovered.call("set_hovered", true)
	# La última línea de la pantalla describe lo que se señala.
	_refresh_screen()


func _unhandled_input(event: InputEvent) -> void:
	if not _is_active:
		return
	if event.is_action_pressed("grab"):
		_on_primary_click()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("secondary"):
		_on_secondary_click()
		get_viewport().set_input_as_handled()


## Clic izquierdo: agregar la casilla al carrito o presionar un botón.
func _on_primary_click() -> void:
	if _hovered is MachineSlot:
		_add_slot_to_cart(_hovered as MachineSlot)
	elif _hovered is MachineButton:
		_press_button(_hovered as MachineButton)
	elif _view == View.KEYPAD:
		# Clic fuera del teclado: volver al frente.
		_set_view(View.FRONT)


## Clic derecho: quitar uno de esa casilla del carrito.
func _on_secondary_click() -> void:
	if _hovered is MachineSlot:
		var slot := _hovered as MachineSlot
		if slot.snack != null:
			GameState.remove_from_cart(slot.snack.id)


func _add_slot_to_cart(slot: MachineSlot) -> void:
	if slot.snack == null:
		return
	var message := _cart_result_text(GameState.add_to_cart(slot.snack.id), slot.snack)
	if message != "":
		_show_message(message)


func _press_button(button: MachineButton) -> void:
	# OK funciona desde cualquier vista. Las demás teclas, desde el frente,
	# solo acercan la cámara: se teclea ya de cerca.
	if button.action == &"confirm":
		_confirm()
		return
	if _view != View.KEYPAD:
		_set_view(View.KEYPAD)
		return
	match button.action:
		&"type":
			if _typed.length() < CODE_MAX_LENGTH:
				_typed += button.symbol
		&"backspace":
			_typed = _typed.left(-1)
		_:
			push_warning("Máquina: botón con acción desconocida '%s'" % button.action)
	_code_message = ""
	_refresh_code_screen()


# --- OK ---

## OK: sin código paga el carrito; con código, lo usa (casilla o secreto).
func _confirm() -> void:
	if _typed == "":
		_checkout()
		return
	var typed := _typed
	_typed = ""
	_refresh_code_screen()
	var secret := Database.find_secret_code(typed)
	if secret != null:
		_show_code_message(tr("¡CÓDIGO!"))
		_show_message(secret.message)
		return
	var slot: MachineSlot = _slots.get(typed)
	if slot == null or slot.snack == null:
		_show_code_message(tr("NO VÁLIDO"))
		return
	# Una casilla: se agrega al carrito y se paga todo de una vez (el OK
	# siempre termina la compra).
	var result := GameState.add_to_cart(slot.snack.id)
	if result == GameState.CartResult.OK:
		_checkout()
	else:
		_show_code_message(typed)
		_show_message(_cart_result_text(result, slot.snack))


## Paga el carrito. Lo que no se pudo pagar se queda en la lista.
func _checkout() -> void:
	if GameState.get_cart_count() == 0:
		_show_message(tr("El carrito está vacío"))
		return
	var result := GameState.checkout_cart()
	var lines: PackedStringArray = []
	if result["bought"] > 0:
		lines.append(tr("Pagaste $%d") % result["spent"])
	match result["failure"]:
		GameState.BuyResult.NO_MONEY:
			lines.append(tr("No alcanzó: el resto sigue en el carrito"))
		GameState.BuyResult.NO_ROOM:
			lines.append(tr("Inventario lleno: el resto sigue en el carrito"))
		GameState.BuyResult.SOLD_OUT:
			lines.append(tr("Se agotó algo del carrito"))
	_show_message("\n".join(lines))


# Texto para la pantalla según el resultado de agregar al carrito ("" = OK).
func _cart_result_text(result: int, snack: SnackData) -> String:
	match result:
		GameState.CartResult.LOCKED:
			return tr("Casilla bloqueada")
		GameState.CartResult.NO_STOCK:
			return tr("No quedan más %s") % snack.display_name
		GameState.CartResult.CART_FULL:
			return tr("Carrito lleno (máx. %d)") % GameState.CART_LIMIT
	return ""


# --- Pantallas ---

func _show_message(text: String) -> void:
	_message = text
	_message_serial += 1
	var serial := _message_serial
	_refresh_screen()
	await get_tree().create_timer(MESSAGE_SECONDS).timeout
	if serial == _message_serial:
		_message = ""
		_refresh_screen()


func _show_code_message(text: String) -> void:
	_code_message = text
	_code_message_serial += 1
	var serial := _code_message_serial
	_refresh_code_screen()
	await get_tree().create_timer(MESSAGE_SECONDS).timeout
	if serial == _code_message_serial:
		_code_message = ""
		_refresh_code_screen()


func _refresh_all() -> void:
	for code: String in _slots:
		_slots[code].refresh()
	_refresh_screen()


## Dibuja la pantalla grande: lista del carrito, total, dinero y, abajo, el
## aviso del momento o lo que señala el cursor.
func _refresh_screen() -> void:
	var lines: PackedStringArray = []
	lines.append(tr("CARRITO  %d/%d") % [GameState.get_cart_count(), GameState.CART_LIMIT])
	var cart := GameState.get_cart()
	if cart.is_empty():
		lines.append(tr("(vacío)"))
	for snack_id: StringName in cart:
		var snack := Database.get_snack(snack_id)
		lines.append("%s ×%d  $%d" % [snack.display_name, cart[snack_id], snack.price * cart[snack_id]])
	lines.append("----------------")
	lines.append(tr("TOTAL   $%d") % GameState.get_cart_total())
	lines.append(tr("DINERO  $%d") % GameState.money)
	lines.append("")
	if _message != "":
		lines.append(_message)
	else:
		lines.append(_describe_hovered())
	_cart_label.text = "\n".join(lines)


## Pantalla chica del teclado: lo tecleado, o un aviso corto.
func _refresh_code_screen() -> void:
	if _code_message != "":
		_code_label.text = _code_message
	elif _typed == "":
		_code_label.text = "_"
	else:
		_code_label.text = _typed


func _describe_hovered() -> String:
	if _hovered is MachineSlot:
		var slot := _hovered as MachineSlot
		if slot.snack == null:
			return "> %s" % slot.code
		return "> %s %s $%d" % [slot.code, slot.snack.display_name, slot.snack.price]
	if _hovered is MachineButton:
		var button := _hovered as MachineButton
		if button.action == &"confirm":
			if _typed != "":
				return tr("> OK: usar el código %s") % _typed
			return tr("> OK: pagar $%d") % GameState.get_cart_total()
		if _view != View.KEYPAD:
			return tr("> Teclado (clic para acercarte)")
	return ""
