extends CanvasLayer
## Menú de pausa (GDD 11 «Pantallas»): Continuar, Opciones, Guardar y salir
## al menú, Salir al escritorio.
##
## Abrirlo pausa TODO el árbol de escenas (get_tree().paused): física,
## animaciones, el reloj de TimeManager (su _process se detiene) y la entrada
## del jugador. Por eso no hace falta avisarle a cada sistema: Godot los
## congela a todos de una vez. Este nodo es el único que sigue vivo
## (process_mode = ALWAYS en la escena) para poder cerrarse.
##
## No cambia el modo del jugador (sentado, en la máquina…): al continuar,
## todo sigue exactamente como estaba, incluido el ratón.
##
## Esc o Start (acción `pause`) lo abre y lo cierra; B / ui_cancel también
## lo cierra. Con Opciones abierto, Esc / B vuelven primero a la lista.
## El menú de depuración va después en el árbol y recibe Esc primero, así
## que Esc con F1 abierto cierra la depuración, no pausa.

@onready var _root: Control = %Root
@onready var _panel: Control = %Panel
@onready var _options_menu: OptionsMenu = %OptionsMenu
@onready var _continue_button: Button = %ContinueButton
@onready var _options_button: Button = %OptionsButton
@onready var _main_menu_button: Button = %MainMenuButton
@onready var _quit_button: Button = %QuitButton

# Cómo estaba el ratón antes de pausar (capturado al caminar, libre en la
# mesa) para dejarlo igual al continuar.
var _mouse_mode_before := Input.MOUSE_MODE_VISIBLE


func _ready() -> void:
	_root.hide()
	_continue_button.pressed.connect(close)
	_quit_button.pressed.connect(_on_quit_pressed)
	_options_button.pressed.connect(_open_options)
	_options_menu.closed.connect(_on_options_closed)
	# TEMPORAL: «Salir al menú» llega con el menú principal. Se ve
	# desactivado para que la pausa ya tenga su forma final.
	_main_menu_button.disabled = true
	_main_menu_button.tooltip_text = tr("Llega con el menú principal")


func _unhandled_input(event: InputEvent) -> void:
	var wants_back := event.is_action_pressed(&"pause") or event.is_action_pressed(&"ui_cancel")
	if _options_menu.visible and wants_back:
		# Desde Opciones, Esc / B regresa a la lista (y guarda las opciones).
		_options_menu.close()
	elif event.is_action_pressed(&"pause"):
		if _root.visible:
			close()
		else:
			open()
	elif _root.visible and event.is_action_pressed(&"ui_cancel"):
		close()
	else:
		return
	get_viewport().set_input_as_handled()


func is_open() -> bool:
	return _root.visible


## Detiene el juego y muestra el menú.
func open() -> void:
	if _root.visible:
		return
	_mouse_mode_before = Input.mouse_mode
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_panel.show()
	_root.show()
	# Con el foco en «Continuar» el menú se maneja también con control
	# (Steam Deck) sin tocar el ratón.
	_continue_button.grab_focus()


## Esconde el menú y el juego sigue donde estaba.
func close() -> void:
	if not _root.visible:
		return
	_root.hide()
	Input.mouse_mode = _mouse_mode_before
	get_tree().paused = false


## Cambia la lista de la pausa por el panel de Opciones.
func _open_options() -> void:
	_panel.hide()
	_options_menu.open()


func _on_options_closed() -> void:
	_panel.show()
	_options_button.grab_focus()


## Guarda y cierra el juego (como cerrar la ventana).
func _on_quit_pressed() -> void:
	SaveManager.save_and_quit()
