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
## lo cierra. El menú de depuración va después en el árbol y recibe Esc
## primero, así que Esc con F1 abierto cierra la depuración, no pausa.

@onready var _root: Control = %Root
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
	# TEMPORAL: Opciones llega en el siguiente paso y «Salir al menú» cuando
	# exista el menú principal. Se ven desactivados para que el menú ya
	# tenga su forma final.
	_options_button.disabled = true
	_options_button.tooltip_text = tr("Próximamente")
	_main_menu_button.disabled = true
	_main_menu_button.tooltip_text = tr("Llega con el menú principal")


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"pause"):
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


## Guarda y cierra el juego (como cerrar la ventana).
func _on_quit_pressed() -> void:
	SaveManager.save_and_quit()
