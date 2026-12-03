extends StaticBody3D
## La máquina expendedora 3D, InfiniteVM3000 (GDD 5.1). Se compra sobre el
## modelo, sin ventanas 2D:
##   1. E frente a ella → modo MÁQUINA: cámara fija al frente, ratón libre.
##      Q para alejarse.
##   2. Cursor sobre una casilla → contorno, y la pantalla grande dice su
##      código, nombre y precio.
##   3. Teclado (siempre a la vista, sin zoom: así se ve el stock, la lista
##      y el dinero mientras se teclea): se teclea la casilla (ej. «A1»).
##      + la agrega al carrito; $ termina la compra.
##   4. $ paga el carrito (todo pasa primero por el carrito: $ con una
##      casilla tecleada no la agrega; paga lo que ya hay y, si el carrito
##      está vacío, avisa que primero se agregue). Con un código secreto, + o $ muestran
##      su mensaje (GDD 13). Lo que no alcanza se queda en el carrito. Ante
##      cualquier error, lo tecleado se borra y la pantalla grande explica.
##   5. Clic izquierdo en una casilla la agrega directo, solo con la mejora
##      «Vidrio Táctil» (fricción que se compra, GDD 8). Clic derecho en una
##      casilla siempre quita una del carrito.
##   6. < con la pantalla chica vacía quita el último snack agregado al
##      carrito (un «deshacer»; presionarlo varias veces lo vacía).
##   7. Lo pagado cae a la bandeja. Cursor al borde de abajo → la cámara
##      baja a la bandeja; al borde de arriba → vuelve al frente (sin clic,
##      estilo FNAF 1). Clic en la tapa la abre o cierra; con la tapa
##      abierta, clic en una bolsa (o E, la primera) la guarda en el
##      inventario. Si no cabe, se queda.
##
## La máquina no guarda estado: el carrito, el stock, la bandeja, el dinero
## y las mejoras viven en GameState. Aquí solo se ve qué señala el cursor,
## se piden cambios y se redibuja con las señales (principios 2 y 4).

# Rejilla de casillas (GDD 5.1): 4 columnas × 5 filas, A1…E4.
const GRID_COLUMNS := 4
const GRID_ROWS := 5
const ROW_LETTERS := "ABCDE"
# Teclas del teclado, fila por fila, desde KeyGrid hacia la derecha y abajo.
# "<" = borrar, "+" = agregar al carrito, "" = hueco. El botón de pagar ($)
# no está aquí: es un nodo propio de la escena (más ancho, en la última fila).
const KEYPAD_LAYOUT: Array[Array] = [
	["A", "1", "2", "3"],
	["B", "4", "5", "6"],
	["C", "7", "8", "9"],
	["D", "<", "0", "+"],
	["E"],
]
const BACKSPACE_SYMBOL := "<"
const ADD_SYMBOL := "+"
# Largo máximo de lo que se teclea (los códigos secretos pueden ser largos).
const CODE_MAX_LENGTH := 8
# Mejora que permite agregar snacks con clic directo en su casilla.
# TEMPORAL: el id vendrá de un UpgradeData cuando exista la tienda.
const DIRECT_CLICK_UPGRADE := &"touch_glass"
# Capa de física «machine_controls» (capa 3 = valor 4): casillas y botones.
const CONTROLS_LAYER_MASK := 4
const PICK_RAY_LENGTH := 3.0
# Segundos que dura un aviso en las pantallas (tiempo real, no de juego: es
# solo para que el jugador alcance a leerlo).
const MESSAGE_SECONDS := 2.5
# Franja de la pantalla (fracción del alto) que cuenta como «borde» para
# cambiar de vista: abajo baja a la bandeja, arriba vuelve al frente.
const EDGE_FRACTION := 0.06
const VIEW_TWEEN_SECONDS := 0.35
# La tapa de la bandeja gira sobre su borde de abajo, hacia el jugador.
const FLAP_OPEN_DEGREES := 80.0
const FLAP_TWEEN_SECONDS := 0.2
# Bolsas que se dibujan en la bandeja; si hay más, un «+N» encima.
const TRAY_VISIBLE_ITEMS := 8
const TRAY_ITEM_SPACING := 0.08
const TRAY_ITEM_SIZE := Vector3(0.07, 0.09, 0.05)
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
@onready var _front_view: Marker3D = %FrontView
@onready var _tray_view: Marker3D = %TrayView
@onready var _tray_flap: MachineButton = %TrayFlap
@onready var _tray_items: Node3D = %TrayItems

# Vistas de la cámara de la máquina.
enum View { FRONT, TRAY }

# Casillas por código ("A1" → su MachineSlot).
var _slots: Dictionary[String, MachineSlot] = {}
# ¿El jugador está usando la máquina? Solo entonces se lee el cursor.
var _is_active := false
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
# Vista actual de la cámara y estado de la tapa de la bandeja (solo visual:
# lo que hay en la bandeja lo guarda GameState).
var _view := View.FRONT
var _tray_open := false
var _view_tween: Tween
var _flap_tween: Tween
# Bolsas de la bandeja, creadas una vez (pool) y mostradas según GameState.
var _tray_bags: Array[TrayItem] = []
var _tray_overflow_label: Label3D


func _ready() -> void:
	_interactable.interacted.connect(_on_interacted)
	EventBus.player_mode_changed.connect(_on_player_mode_changed)
	EventBus.machine_stock_changed.connect(_refresh_all)
	EventBus.cart_changed.connect(_refresh_screen)
	EventBus.money_changed.connect(func(_amount: int) -> void: _refresh_screen())
	EventBus.upgrades_changed.connect(_refresh_screen)
	EventBus.tray_changed.connect(_refresh_tray)
	_build_slots()
	_build_keypad()
	_build_tray()
	_refresh_all()
	_refresh_code_screen()
	_refresh_tray()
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
			match symbol:
				BACKSPACE_SYMBOL:
					key.action = &"backspace"
				ADD_SYMBOL:
					key.action = &"add"
				_:
					key.action = &"type"
			key.symbol = symbol
			key.position = Vector3(column * key_spacing.x, -row * key_spacing.y, 0.0)
			_key_grid.add_child(key)


# Crea las bolsas de la bandeja (TRAY_VISIBLE_ITEMS, ocultas) y el «+N».
# Las bolsas se pueden señalar (clic = guardar), pero no tienen física.
func _build_tray() -> void:
	var first_x := -(TRAY_VISIBLE_ITEMS - 1) * TRAY_ITEM_SPACING / 2.0
	for i in TRAY_VISIBLE_ITEMS:
		var bag := TrayItem.new()
		bag.position = Vector3(first_x + i * TRAY_ITEM_SPACING, TRAY_ITEM_SIZE.y / 2.0, 0.0)
		_tray_items.add_child(bag)
		bag.setup(i, TRAY_ITEM_SIZE, CONTROLS_LAYER_MASK)
		_tray_bags.append(bag)
	_tray_overflow_label = Label3D.new()
	_tray_overflow_label.pixel_size = 0.001
	_tray_overflow_label.font_size = 40
	_tray_overflow_label.position = Vector3(0.0, TRAY_ITEM_SIZE.y + 0.04, 0.0)
	_tray_overflow_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_tray_items.add_child(_tray_overflow_label)


func _on_interacted(_by: Node) -> void:
	EventBus.machine_view_requested.emit(_view_camera, _stand_point)


func _on_player_mode_changed(mode: int) -> void:
	_is_active = mode == Player.Mode.MACHINE
	set_physics_process(_is_active)
	if _is_active:
		# Siempre se empieza mirando al frente (avisa al HUD de la vista).
		_set_view(View.FRONT, false)
	else:
		_set_hovered(null)
		_typed = ""
		_refresh_code_screen()
		# Al alejarse, la cámara vuelve al frente y la tapa se cierra.
		_set_view(View.FRONT, false)
		_set_tray_open(false, false)


# --- Cursor ---

func _physics_process(_delta: float) -> void:
	_check_screen_edges()
	var hit := ScreenCursor.pick(_view_camera, CONTROLS_LAYER_MASK, PICK_RAY_LENGTH)
	var target := hit.get("collider") as Node3D
	if not (target is MachineSlot or target is MachineButton or target is TrayItem):
		target = null
	# Cada vista tiene sus controles: abajo solo la tapa y las bolsas; al
	# frente, todo lo demás (así no se usa algo que apenas asoma en la orilla).
	# Las bolsas solo se alcanzan con la tapa abierta.
	var in_tray := target != null and (target == _tray_flap or target is TrayItem)
	if target != null and (_view == View.TRAY) != in_tray:
		target = null
	if target is TrayItem and not _tray_open:
		target = null
	_set_hovered(target)


# Cambio de vista sin clic (estilo FNAF 1): el cursor en la franja de abajo
# baja a la bandeja; en la de arriba vuelve al frente. Como las franjas son
# distintas, quedarse en el borde no hace que la cámara vaya y venga.
func _check_screen_edges() -> void:
	var viewport := get_viewport()
	var height := viewport.get_visible_rect().size.y
	var cursor_y := ScreenCursor.get_screen_position(viewport).y
	if _view == View.FRONT and cursor_y >= height * (1.0 - EDGE_FRACTION):
		_set_view(View.TRAY, true)
	elif _view == View.TRAY and cursor_y <= height * EDGE_FRACTION:
		_set_view(View.FRONT, true)


## Mueve la cámara a la vista pedida (animada o de golpe) y avisa al HUD
## para que cambie la ayuda de controles.
func _set_view(view: View, animated: bool) -> void:
	_view = view
	var target := _front_view.transform if view == View.FRONT else _tray_view.transform
	if _view_tween != null:
		_view_tween.kill()
	if animated:
		_view_tween = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		_view_tween.tween_property(_view_camera, "transform", target, VIEW_TWEEN_SECONDS)
	else:
		_view_camera.transform = target
	EventBus.machine_view_changed.emit(view == View.TRAY)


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
	elif event.is_action_pressed("interact"):
		_take_from_tray()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("secondary"):
		_on_secondary_click()
		get_viewport().set_input_as_handled()


## Clic izquierdo: presionar un botón, guardar una bolsa de la bandeja o,
## con la mejora, agregar la casilla.
func _on_primary_click() -> void:
	if _hovered is MachineButton:
		_press_button(_hovered as MachineButton)
	elif _hovered is TrayItem:
		_take_tray_bag((_hovered as TrayItem).index)
	elif _hovered is MachineSlot:
		var slot := _hovered as MachineSlot
		if slot.snack == null:
			return
		if GameState.has_upgrade(DIRECT_CLICK_UPGRADE):
			_add_to_cart(slot)
		else:
			# Sin la mejora se teclea: la pantalla recuerda cómo.
			_show_message(tr("Teclea %s y presiona +") % slot.code)


## Clic derecho: quitar uno de esa casilla del carrito (siempre se puede).
func _on_secondary_click() -> void:
	if _hovered is MachineSlot:
		var slot := _hovered as MachineSlot
		if slot.snack != null:
			GameState.remove_from_cart(slot.snack.id)


func _press_button(button: MachineButton) -> void:
	match button.action:
		&"type":
			if _typed.length() < CODE_MAX_LENGTH:
				_typed += button.symbol
			# Al escribir, un aviso viejo de la pantalla chica se va.
			_code_message = ""
		&"backspace":
			if _typed == "":
				_undo_last_cart_add()
			else:
				_typed = _typed.left(-1)
			_code_message = ""
		&"add":
			_use_typed_code(false)
		&"confirm":
			_use_typed_code(true)
		&"tray_flap":
			_set_tray_open(not _tray_open, true)
		_:
			push_warning("Máquina: botón con acción desconocida '%s'" % button.action)
	_refresh_code_screen()


# --- + y $ ---

## Usa lo tecleado. `and_pay` = true para $, false para +. Lo tecleado se
## borra (salió bien o no; si hubo un error, la pantalla grande dice por
## qué), salvo una casilla válida con $: se queda para agregarla con +.
##   - Nada tecleado: $ paga el carrito; + pide teclear una casilla.
##   - Un código secreto: muestra su mensaje (con + o $).
##   - Una casilla: + la agrega al carrito (y se borra). $ no la agrega
##     (todo pasa primero por el carrito): paga lo que ya hay en el carrito,
##     o, si está vacío, avisa que primero se agregue con +. En ambos casos
##     la casilla sigue escrita, lista para el +.
func _use_typed_code(and_pay: bool) -> void:
	if _typed == "":
		if and_pay:
			_checkout()
		else:
			_show_message(tr("Teclea una casilla (ej. A1) y presiona +"))
		return
	var typed := _typed
	_typed = ""
	var secret := Database.find_secret_code(typed)
	if secret != null:
		_show_code_message(tr("¡CÓDIGO!"))
		_show_message(secret.message)
		return
	var slot: MachineSlot = _slots.get(typed)
	if slot == null or slot.snack == null:
		_show_message(tr("Código no válido: %s") % typed)
		return
	if and_pay:
		# Sigue escrita: solo + la usa (y la borra).
		_typed = typed
		if GameState.get_cart_count() > 0:
			_checkout()
		else:
			_show_message(tr("Primero agrega %s al carrito con +") % typed)
		return
	_add_to_cart(slot)


## Agrega una de esa casilla al carrito (con + o, con la mejora, con clic).
## Si no se pudo, la pantalla grande dice por qué. La pantalla chica no
## muestra nada: lo tecleado ya se borró.
func _add_to_cart(slot: MachineSlot) -> void:
	var result := GameState.add_to_cart(slot.snack.id)
	if result != GameState.CartResult.OK:
		_show_message(_cart_result_text(result, slot.snack))


## < sin nada tecleado: quita del carrito el último snack agregado.
func _undo_last_cart_add() -> void:
	var removed := GameState.remove_last_from_cart()
	if removed == &"":
		_show_message(tr("El carrito está vacío"))
	else:
		_show_message(tr("Quitado del carrito: %s") % Database.get_snack(removed).display_name)


## Paga el carrito. Lo que no se pudo pagar se queda en la lista.
func _checkout() -> void:
	if GameState.get_cart_count() == 0:
		_show_message(tr("El carrito está vacío"))
		return
	var result := GameState.checkout_cart()
	var lines: PackedStringArray = []
	if result["bought"] > 0:
		lines.append(tr("Pagaste $%d") % result["spent"])
		lines.append(tr("Recógelo abajo, en la bandeja"))
	match result["failure"]:
		GameState.BuyResult.NO_MONEY:
			lines.append(tr("No alcanzó: el resto sigue en el carrito"))
		GameState.BuyResult.SOLD_OUT:
			lines.append(tr("Se agotó algo del carrito"))
	_show_message("\n".join(lines))


# Texto para la pantalla según el resultado de agregar al carrito.
func _cart_result_text(result: int, snack: SnackData) -> String:
	match result:
		GameState.CartResult.LOCKED:
			return tr("Casilla bloqueada")
		GameState.CartResult.NO_STOCK:
			return tr("No quedan más %s") % snack.display_name
		GameState.CartResult.CART_FULL:
			return tr("Carrito lleno (máx. %d)") % GameState.CART_LIMIT
	return ""


# --- Bandeja ---

## Abre o cierra la tapa (girándola sobre su borde de abajo).
func _set_tray_open(open: bool, animated: bool) -> void:
	_tray_open = open
	var angle := deg_to_rad(FLAP_OPEN_DEGREES) if open else 0.0
	if _flap_tween != null:
		_flap_tween.kill()
	if animated:
		_flap_tween = create_tween()
		_flap_tween.tween_property(_tray_flap, "rotation:x", angle, FLAP_TWEEN_SECONDS)
	else:
		_tray_flap.rotation.x = angle


## E en la máquina: guarda en el inventario el primer snack de la bandeja.
## Solo mirando la bandeja y con la tapa abierta; si algo falla, un aviso
## dice por qué (el snack se queda en la bandeja).
func _take_from_tray() -> void:
	if _view != View.TRAY:
		return
	if not _tray_open:
		EventBus.notification_requested.emit(tr("Primero abre la bandeja (clic en la tapa)"))
	elif GameState.get_tray().is_empty():
		EventBus.notification_requested.emit(tr("La bandeja está vacía"))
	else:
		_take_tray_bag(0)


## Guarda en el inventario la bolsa número `index` de la bandeja (clic en
## ella, o E para la primera). Si no cabe, un aviso; se queda en la bandeja.
func _take_tray_bag(index: int) -> void:
	if not GameState.take_from_tray(index):
		EventBus.notification_requested.emit(tr("Inventario lleno: el snack se queda en la bandeja"))


## Dibuja la bandeja según GameState: una bolsa de color por snack (hasta
## TRAY_VISIBLE_ITEMS), «+N» si hay más, y el total en la tapa.
func _refresh_tray() -> void:
	var tray := GameState.get_tray()
	for i in _tray_bags.size():
		_tray_bags[i].show_snack(tray[i] if i < tray.size() else &"")
	var extra := tray.size() - TRAY_VISIBLE_ITEMS
	_tray_overflow_label.text = "+%d" % extra if extra > 0 else ""
	if tray.is_empty():
		_tray_flap.set_label_text(tr("BANDEJA"))
	else:
		_tray_flap.set_label_text(tr("BANDEJA (%d)") % tray.size())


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
		if not GameState.is_snack_unlocked(slot.snack.id):
			return tr("> %s ??? (bloqueado)") % slot.code
		return tr("> %s %s $%d\n  (quedan %d)") % [slot.code, slot.snack.display_name,
				slot.snack.price, GameState.get_stock(slot.snack.id)]
	if _hovered is MachineButton:
		var button := _hovered as MachineButton
		match button.action:
			&"confirm":
				return tr("> $: pagar $%d") % GameState.get_cart_total()
			&"add":
				return tr("> +: agregar al carrito")
			&"backspace":
				if _typed == "":
					return tr("> <: quitar el último del carrito")
				return tr("> <: borrar")
	return ""
