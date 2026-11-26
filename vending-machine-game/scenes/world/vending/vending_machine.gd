extends StaticBody3D
## La máquina expendedora 3D, InfiniteVM3000 (GDD 5.1). Se compra sobre el
## modelo, sin ventanas 2D:
##   1. E frente a ella → modo MÁQUINA: cámara fija al frente, ratón libre.
##      Q para alejarse.
##   2. Cursor sobre una casilla → contorno. Clic izquierdo la agrega al
##      carrito; clic derecho quita una.
##   3. La pantalla grande (LCD) muestra la lista del carrito y el total.
##   4. El botón OK paga todo de una vez; lo que no alcanzó se queda en el
##      carrito.
##
## La máquina no guarda estado: el carrito, el stock y el dinero viven en
## GameState. Aquí solo se ve qué señala el cursor, se piden cambios y se
## redibuja con las señales (principios 2 y 4).
##
## Pendiente (pasos siguientes): teclado con zoom, pantalla chica y código
## secreto; bandeja con su propia vista (ratón abajo) y bolsas que caen.

# Rejilla de casillas (GDD 5.1): 4 columnas × 5 filas, A1…E4.
const GRID_COLUMNS := 4
const GRID_ROWS := 5
const ROW_LETTERS := "ABCDE"
# Capa de física «machine_controls» (capa 3 = valor 4): casillas y botones.
const CONTROLS_LAYER_MASK := 4
const PICK_RAY_LENGTH := 3.0
# Segundos que dura un aviso en la pantalla (tiempo real, no de juego: es
# solo para que el jugador alcance a leerlo).
const MESSAGE_SECONDS := 2.5
const SLOT_SCENE := preload("res://scenes/world/vending/machine_slot.tscn")

## Distancia entre casillas: (columnas, filas) en metros. La casilla A1 va
## donde está el nodo SlotGrid; las demás se acomodan a la derecha y abajo.
@export var slot_spacing := Vector2(0.17, 0.24)

@onready var _interactable: Interactable = $Interactable
@onready var _view_camera: Camera3D = %ViewCamera
@onready var _stand_point: Marker3D = %StandPoint
@onready var _slot_grid: Node3D = %SlotGrid
@onready var _cart_label: Label3D = %CartLabel

# Casillas por código ("A1" → su MachineSlot).
var _slots: Dictionary[String, MachineSlot] = {}
# ¿El jugador está usando la máquina? Solo entonces se lee el cursor.
var _is_active := false
# Lo que señala el cursor: un MachineSlot, un MachineButton o null.
var _hovered: Node3D = null
# Aviso temporal en la pantalla («No alcanzó el dinero»…). Cada aviso nuevo
# sube el número para que el temporizador de uno viejo no borre el nuevo.
var _message := ""
var _message_serial := 0


func _ready() -> void:
	_interactable.interacted.connect(_on_interacted)
	EventBus.player_mode_changed.connect(_on_player_mode_changed)
	EventBus.machine_stock_changed.connect(_refresh_all)
	EventBus.cart_changed.connect(_refresh_screen)
	EventBus.money_changed.connect(func(_amount: int) -> void: _refresh_screen())
	_build_slots()
	_refresh_all()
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


func _on_interacted(_by: Node) -> void:
	EventBus.machine_view_requested.emit(_view_camera, _stand_point)


func _on_player_mode_changed(mode: int) -> void:
	_is_active = mode == Player.Mode.MACHINE
	set_physics_process(_is_active)
	if not _is_active:
		_set_hovered(null)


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
		var slot := _hovered as MachineSlot
		if slot.snack == null:
			return
		match GameState.add_to_cart(slot.snack.id):
			GameState.CartResult.LOCKED:
				_show_message(tr("Casilla bloqueada"))
			GameState.CartResult.NO_STOCK:
				_show_message(tr("No quedan más %s") % slot.snack.display_name)
			GameState.CartResult.CART_FULL:
				_show_message(tr("Carrito lleno (máx. %d)") % GameState.CART_LIMIT)
	elif _hovered is MachineButton:
		_press_button((_hovered as MachineButton).action)


## Clic derecho: quitar uno de esa casilla del carrito.
func _on_secondary_click() -> void:
	if _hovered is MachineSlot:
		var slot := _hovered as MachineSlot
		if slot.snack != null:
			GameState.remove_from_cart(slot.snack.id)


func _press_button(action: StringName) -> void:
	match action:
		&"confirm":
			_checkout()
		_:
			push_warning("Máquina: botón con acción desconocida '%s'" % action)


## OK: paga el carrito. Lo que no se pudo pagar se queda en la lista.
func _checkout() -> void:
	if GameState.get_cart_count() == 0:
		_show_message(tr("El carrito está vacío"))
		return
	var result := GameState.checkout_cart()
	var text := ""
	if result["bought"] > 0:
		text = tr("Pagaste $%d") % result["spent"]
	match result["failure"]:
		GameState.BuyResult.NO_MONEY:
			text += ("\n" if text != "" else "") + tr("No alcanzó: el resto sigue en el carrito")
		GameState.BuyResult.NO_ROOM:
			text += ("\n" if text != "" else "") + tr("Inventario lleno: el resto sigue en el carrito")
		GameState.BuyResult.SOLD_OUT:
			text += ("\n" if text != "" else "") + tr("Se agotó algo del carrito")
	_show_message(text)


# --- Pantalla ---

func _show_message(text: String) -> void:
	_message = text
	_message_serial += 1
	var serial := _message_serial
	_refresh_screen()
	await get_tree().create_timer(MESSAGE_SECONDS).timeout
	if serial == _message_serial:
		_message = ""
		_refresh_screen()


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


func _describe_hovered() -> String:
	if _hovered is MachineSlot:
		var slot := _hovered as MachineSlot
		if slot.snack == null:
			return "> %s" % slot.code
		return "> %s %s $%d" % [slot.code, slot.snack.display_name, slot.snack.price]
	if _hovered is MachineButton and (_hovered as MachineButton).action == &"confirm":
		return tr("> OK: pagar $%d") % GameState.get_cart_total()
	return ""
