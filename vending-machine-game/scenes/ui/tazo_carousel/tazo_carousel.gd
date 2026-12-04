extends CanvasLayer
## Carrusel de los tazos de la mesa (GDD 5.3): un tazo al centro y los demás
## a los lados, cada vez más chicos y oscuros, encimados como una baraja
## abierta. Es infinito: después del último vuelve el primero. Debajo, la
## carta del tazo del centro con Coleccionar, Empacar (para vender) o
## Reciclar (GDD 5.8 y 11). Es el único lugar donde se decide qué hacer con
## un tazo de la mesa.
##
## Lo abre la señal tazo_carousel_requested (la emite la mesa). Para actuar
## le PIDE a GameState; nunca toca dinero, Brillos ni colección por su
## cuenta. Se redibuja al recibir table_tazos_changed (principio 4: nada se
## consulta en _process). Al cerrarse avisa con tazo_carousel_closed para
## que la mesa vuelva a aceptar entrada.
##
## Teclas (acciones del Input Map; los botones también se pueden usar con
## clic): tazo_collect / tazo_pack / tazo_recycle para actuar, stand_up (Q)
## para volver a la mesa (otra Q ya levanta al jugador).
##
## Pendiente: la serie en la carta y la animación de revelación del tazo.

## Nombre visible de cada rareza (pasa por tr() al mostrarse).
const RARITY_NAMES: Dictionary = {
	TazoData.Rarity.JUNK: "Basura",
	TazoData.Rarity.COMMON: "Común",
	TazoData.Rarity.UNCOMMON: "Poco común",
	TazoData.Rarity.RARE: "Raro",
	TazoData.Rarity.EPIC: "Épico",
	TazoData.Rarity.LEGENDARY: "Legendario",
	TazoData.Rarity.MAGIC: "Mágico",
	TazoData.Rarity.CORRUPT: "Corrupto",
}

# Tazos visibles a cada lado del centro.
const SIDE_SLOTS := 3
# Diámetro (px) del disco del centro.
const SLOT_SIZE := 190.0
# Parte de cada disco de los lados que queda tapada por el de enfrente
# (como una baraja abierta): 0.2 = 20 % tapado, 80 % a la vista.
const COVERED := 0.2
# Por cada paso hacia un lado: tamaño que conserva y brillo que pierde.
const SIDE_SCALE := 0.74
const SIDE_DARKEN := 0.28
# Altura del centro del carrusel (fracción de la pantalla, desde arriba).
const RING_HEIGHT := 0.34
# Lo que tarda en girar un paso.
const SCROLL_SECONDS := 0.18

@onready var _root: Control = %Root
@onready var _dimmer: ColorRect = %Dimmer
@onready var _ring: Control = %Ring
@onready var _count_label: Label = %CountLabel
@onready var _name_label: Label = %NameLabel
@onready var _rarity_label: Label = %RarityLabel
@onready var _back_label: Label = %BackLabel
@onready var _status_label: Label = %StatusLabel
@onready var _hint_label: Label = %HintLabel
@onready var _collect_button: Button = %CollectButton
@onready var _pack_button: Button = %SellButton
@onready var _recycle_button: Button = %RecycleButton
@onready var _close_button: Button = %CloseButton

# Discos del carrusel (pool fijo: se reacomodan, nunca se crean al girar).
var _slots: Array[Panel] = []
var _slot_styles: Array[StyleBoxFlat] = []
var _slot_labels: Array[Label] = []
# Cuántos pasos está cada disco del centro (para traerlo con un clic).
var _slot_steps: Array[int] = []
# Índice (en GameState.get_table_tazos()) del tazo del centro.
var _center := 0
# Desplazamiento animado mientras gira: al girar, el centro cambia de
# golpe y esto va de ±1 a 0, así los discos se deslizan a su lugar.
var _offset := 0.0
var _scroll_tween: Tween
# Nombres de las teclas de cada acción (ej. «C»), para los botones.
var _collect_key := ""
var _pack_key := ""
var _recycle_key := ""


func _ready() -> void:
	_root.hide()
	_build_slots()
	EventBus.tazo_carousel_requested.connect(open)
	EventBus.table_tazos_changed.connect(_on_table_tazos_changed)
	_collect_button.pressed.connect(_on_collect_pressed)
	_pack_button.pressed.connect(_on_pack_pressed)
	_recycle_button.pressed.connect(_on_recycle_pressed)
	_close_button.pressed.connect(close)
	_ring.resized.connect(_layout)
	# Si el día termina (desmayo) con el carrusel abierto, se cierra.
	EventBus.day_ended.connect(func(_summary: Dictionary) -> void:
		if _root.visible:
			close())
	# Clic fuera de los tazos y de la carta (sobre el fondo oscuro) cierra.
	_dimmer.gui_input.connect(_on_dimmer_gui_input)
	_hint_label.text = tr("Rueda o ← →: girar · Clic en uno de los lados: traerlo al centro")
	_collect_key = ActionKey.name_of(&"tazo_collect")
	_pack_key = ActionKey.name_of(&"tazo_pack")
	_recycle_key = ActionKey.name_of(&"tazo_recycle")
	_close_button.text = tr("Volver a la mesa (%s)") % ActionKey.name_of(&"stand_up")


## Abre el carrusel con el tazo `index` de la mesa al centro.
func open(index: int) -> void:
	var count := GameState.get_table_tazos().size()
	if index < 0 or index >= count:
		EventBus.tazo_carousel_closed.emit()
		return
	_center = index
	_offset = 0.0
	_root.show()
	_layout()
	_update_card()


func close() -> void:
	if _scroll_tween != null:
		_scroll_tween.kill()
	_root.hide()
	EventBus.tazo_carousel_closed.emit()


# --- Entrada ---

## La entrada del carrusel va en _input (antes que la UI y que el jugador):
## si no, la rueda sobre el fondo o las flechas sobre los botones se las
## quedaría la interfaz, y Q levantaría al jugador de la mesa.
func _input(event: InputEvent) -> void:
	if not _root.visible:
		return
	if event.is_action_pressed(&"tazo_next"):
		_scroll_by(1)
	elif event.is_action_pressed(&"tazo_prev"):
		_scroll_by(-1)
	elif event.is_action_pressed(&"stand_up"):
		# Primero se vuelve a la mesa; levantarse pide otra Q.
		close()
	elif event.is_action_pressed(&"tazo_collect"):
		_press(_collect_button)
	elif event.is_action_pressed(&"tazo_pack"):
		_press(_pack_button)
	elif event.is_action_pressed(&"tazo_recycle"):
		_press(_recycle_button)
	elif event.is_action_pressed(&"phone"):
		pass  # El teléfono quedaría debajo del carrusel: primero se cierra con Q.
	else:
		return
	get_viewport().set_input_as_handled()


## La tecla hace lo mismo que el clic, y solo si el botón está activo.
func _press(button: Button) -> void:
	if not button.disabled:
		button.pressed.emit()


func _on_dimmer_gui_input(event: InputEvent) -> void:
	var click := event as InputEventMouseButton
	if click != null and click.pressed and click.button_index == MOUSE_BUTTON_LEFT:
		close()


## Clic en un disco de los lados: gira hasta traerlo al centro.
func _on_slot_gui_input(event: InputEvent, slot_index: int) -> void:
	var click := event as InputEventMouseButton
	if click != null and click.pressed and click.button_index == MOUSE_BUTTON_LEFT:
		_scroll_by(_slot_steps[slot_index])
		get_viewport().set_input_as_handled()


# --- Carrusel ---

## Crea los discos una sola vez: los del centro, los de cada lado y uno
## extra por lado (transparente) para que entren y salgan suave al girar.
func _build_slots() -> void:
	for i in SIDE_SLOTS * 2 + 3:
		var slot := Panel.new()
		var style := StyleBoxFlat.new()
		# Esquinas de la mitad del tamaño = círculo.
		style.set_corner_radius_all(int(SLOT_SIZE * 0.5))
		style.set_border_width_all(6)
		slot.add_theme_stylebox_override(&"panel", style)
		slot.size = Vector2(SLOT_SIZE, SLOT_SIZE)
		# Escala desde su centro, no desde la esquina.
		slot.pivot_offset = slot.size * 0.5
		var label := Label.new()
		label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.add_theme_font_size_override(&"font_size", 30)
		label.add_theme_constant_override(&"outline_size", 8)
		label.add_theme_color_override(&"font_outline_color", Color.BLACK)
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		slot.add_child(label)
		slot.gui_input.connect(_on_slot_gui_input.bind(i))
		_ring.add_child(slot)
		_slots.append(slot)
		_slot_styles.append(style)
		_slot_labels.append(label)
		_slot_steps.append(0)


## Gira `steps` lugares (positivo: hacia la derecha). Es infinito: el
## índice da la vuelta.
func _scroll_by(steps: int) -> void:
	var count := GameState.get_table_tazos().size()
	if count <= 1 or steps == 0:
		return
	_center = posmod(_center + steps, count)
	# Si se gira muy rápido, no acumular más de lo que se ve.
	_offset = clampf(_offset + steps, -SIDE_SLOTS - 1.0, SIDE_SLOTS + 1.0)
	if _scroll_tween != null:
		_scroll_tween.kill()
	_scroll_tween = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_scroll_tween.tween_method(_set_offset, _offset, 0.0, SCROLL_SECONDS)
	_update_card()


func _set_offset(value: float) -> void:
	_offset = value
	_layout()


## Acomoda los discos: tamaño, lugar, brillo y orden según su distancia al
## centro. Con pocos tazos se muestran menos a los lados (nunca repetidos).
func _layout() -> void:
	for slot in _slots:
		slot.hide()
	var tazos := GameState.get_table_tazos()
	var count := tazos.size()
	if not _root.visible or count == 0:
		return
	var left := mini(SIDE_SLOTS, floori((count - 1) / 2.0))
	var right := mini(SIDE_SLOTS, count - 1 - left)
	# Los extra (para entrar y salir suave) solo si hay tazos de sobra.
	var extra_left := 1 if count >= left + right + 2 else 0
	var extra_right := 1 if count >= left + right + 3 else 0
	var center_position := Vector2(_ring.size.x * 0.5, _ring.size.y * RING_HEIGHT)
	var shown: Array[Panel] = []
	var distances: Array[float] = []
	var slot_index := 0
	for k in range(-left - extra_left, right + extra_right + 1):
		var step := k + _offset
		var distance := absf(step)
		var side_limit := float(left if step < 0.0 else right)
		var slot := _slots[slot_index]
		var tazo := Database.get_tazo(tazos[posmod(_center + k, count)]["tazo_id"])
		var color := TazoData.get_rarity_color(tazo.rarity)
		_slot_styles[slot_index].bg_color = color
		_slot_styles[slot_index].border_color = color.darkened(0.45)
		_slot_labels[slot_index].text = tazo.code
		_slot_steps[slot_index] = k
		var size_factor := pow(SIDE_SCALE, distance)
		slot.scale = Vector2(size_factor, size_factor)
		slot.position = center_position + Vector2(_step_x(step), 0.0) - slot.size * 0.5
		# Más oscuro mientras más lejos; los extra se desvanecen en la orilla.
		var light := maxf(1.0 - SIDE_DARKEN * distance, 0.15)
		var alpha := clampf(side_limit + 1.0 - distance, 0.0, 1.0)
		slot.modulate = Color(light, light, light, alpha)
		slot.mouse_filter = Control.MOUSE_FILTER_STOP if alpha > 0.5 else Control.MOUSE_FILTER_IGNORE
		slot.show()
		shown.append(slot)
		distances.append(distance)
		slot_index += 1
	# Orden de dibujo (y de clic): de los más lejanos al del centro, así el
	# del centro queda encima de los que se enciman con él.
	var order := range(shown.size())
	order.sort_custom(func(a: int, b: int) -> bool: return distances[a] > distances[b])
	for i in order:
		_ring.move_child(shown[i], -1)


## Distancia horizontal (px) del centro a un disco que está a `step` pasos.
## Cada disco queda detrás del anterior (más cerca del centro), tapado en
## COVERED de su ancho. Entre dos pasos (al girar) se interpola.
func _step_x(step: float) -> float:
	var distance := absf(step)
	var whole := floori(distance)
	var x := lerpf(_deck_x(whole), _deck_x(whole + 1), distance - whole)
	return x * signf(step)


## Distancia del centro al disco del paso entero `steps`: se suman, paso a
## paso, el radio del de enfrente y lo que se asoma el de atrás.
func _deck_x(steps: int) -> float:
	var x := 0.0
	var front_radius := SLOT_SIZE * 0.5
	for i in steps:
		var back_radius := front_radius * SIDE_SCALE
		x += front_radius + back_radius - back_radius * 2.0 * COVERED
		front_radius = back_radius
	return x


# --- Carta del tazo del centro ---

func _update_card() -> void:
	var table_tazos := GameState.get_table_tazos()
	if _center >= table_tazos.size():
		return
	var index := _center
	var tazo := Database.get_tazo(table_tazos[index]["tazo_id"])
	_count_label.text = tr("Tazo %d de %d en la bandeja") % [index + 1, table_tazos.size()]
	_name_label.text = "%s · %s" % [tazo.code, tazo.display_name]
	_rarity_label.text = tr(RARITY_NAMES[tazo.rarity])
	_rarity_label.modulate = TazoData.get_rarity_color(tazo.rarity)
	_back_label.text = "«%s»" % tr(tazo.back_text)

	# Estado de colección: el Basura no tiene álbum; los repetidos se marcan.
	var can_collect := GameState.can_collect_table_tazo(index)
	if tazo.rarity == TazoData.Rarity.JUNK:
		_status_label.text = tr("No va en ningún álbum")
	elif GameState.has_in_collection(tazo.id):
		_status_label.text = tr("Ya lo tienes")
	else:
		_status_label.text = tr("¡Nuevo para tu colección!")
	# GDD 5.8: si no se puede coleccionar, el botón queda en gris.
	_collect_button.disabled = not can_collect
	_collect_button.text = tr("Coleccionar (%s)") % _collect_key

	# Empacar = mandarlo a la caja de envío. Solo si la caja está junto a
	# la mesa y tiene lugar; si no, el botón queda en gris y se explica por qué.
	_pack_button.text = tr("Empacar $%d (%s)") % [GameState.get_table_tazo_sale_price(index), _pack_key]
	_pack_button.disabled = not GameState.can_pack()
	if GameState.get_box_location() != GameState.BoxLocation.TABLE:
		_status_label.text += "\n" + tr("La caja de envío no está junto a la mesa")
	elif GameState.is_box_full():
		_status_label.text += "\n" + tr("La caja de envío está llena (%d/%d): llévala a la puerta") % [
			GameState.get_shipping_box_count(), GameState.SHIPPING_BOX_CAPACITY]
	_recycle_button.text = tr("Reciclar ✦%d (%s)") % [Economy.get_recycle_shines(tazo), _recycle_key]


## Los tazos de la mesa cambiaron (se coleccionó, empacó o recicló uno). El
## que estaba al centro se fue y su lugar lo toma el siguiente; sin tazos,
## el carrusel se cierra.
func _on_table_tazos_changed() -> void:
	if not _root.visible:
		return
	var count := GameState.get_table_tazos().size()
	if count == 0:
		close()
		return
	_center = posmod(_center, count)
	_layout()
	_update_card()


func _on_collect_pressed() -> void:
	GameState.collect_table_tazo(_center)


func _on_pack_pressed() -> void:
	var price := GameState.pack_table_tazo(_center)
	if price >= 0:
		EventBus.notification_requested.emit(tr("Empacado en la caja de envío: $%d") % price)


func _on_recycle_pressed() -> void:
	GameState.recycle_table_tazo(_center)
