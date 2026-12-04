extends Node
## SaveManager: convierte GameState a JSON y de vuelta.
##
## Guarda en user:// con número de versión (para migrar partidas viejas) y
## maneja 3 ranuras. Solo sabe CÓMO guardar (archivo, formato, versión);
## QUÉ se guarda lo decide GameState con get_save_data().
##
## No hace: guardar nodos ni posiciones físicas. Solo ids y números.
##
## Pendiente: meta.json aparte para los Ecos (cuando existan) y el menú
## principal para elegir ranura. Por ahora se usa siempre la ranura 1 y se
## carga sola al iniciar si existe.

## Súbelo cuando cambie la forma de los datos guardados, y agrega en
## _migrate() cómo convertir los de versiones anteriores.
const SAVE_VERSION := 1
const SLOT_COUNT := 3
const SLOT_PATH := "user://save_slot_%d.json"
## Opciones del jugador: un solo archivo para todas las ranuras.
const SETTINGS_PATH := "user://settings.cfg"

## Ranura en uso (1 a SLOT_COUNT).
var current_slot := 1
## Opciones en uso (volumen, ratón, pantalla). Las escenas las leen y, al
## cambiarlas, llaman a apply_settings() y luego a save_settings().
var settings := GameSettings.new()

# true tras borrar todo: al cerrar la ventana ya no se guarda.
var _skip_save_on_close := false


func _ready() -> void:
	# Las opciones van primero: AudioManager (siguiente autoload) y las
	# escenas las leen en su _ready.
	load_settings()
	# Corre después de GameState y TimeManager (orden de autoloads), así que
	# la partida ya está cargada cuando las escenas leen sus valores en _ready.
	if has_save(current_slot):
		load_game(current_slot)


## Al cerrar la ventana se guarda (GDD 14: salir a mitad del día guarda el
## estado). Godot avisa con esta notificación antes de cerrar.
func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and not _skip_save_on_close:
		save_game()


## Lee user://settings.cfg (si no existe, quedan los valores por defecto)
## y aplica la pantalla completa.
func load_settings() -> void:
	var config := ConfigFile.new()
	if config.load(SETTINGS_PATH) == OK:
		settings.load_from(config)
	_apply_window_mode()


## Escribe las opciones actuales en user://settings.cfg.
func save_settings() -> bool:
	var config := ConfigFile.new()
	settings.save_to(config)
	var error := config.save(SETTINGS_PATH)
	if error != OK:
		push_error("SaveManager: no se pudieron guardar las opciones (%s)" % error)
		return false
	return true


## Aplica las opciones ya cambiadas en `settings`: la ventana aquí (no tiene
## otro dueño) y el resto lo aplica quien escucha settings_changed.
func apply_settings() -> void:
	_apply_window_mode()
	EventBus.settings_changed.emit()


func _apply_window_mode() -> void:
	# Sin ventana (pruebas automáticas) no hay nada que cambiar.
	if DisplayServer.get_name() == "headless":
		return
	var current := DisplayServer.window_get_mode()
	var is_fullscreen := current == DisplayServer.WINDOW_MODE_FULLSCREEN \
			or current == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN
	# Solo se cambia si hace falta: así una ventana maximizada se queda así.
	if is_fullscreen == settings.fullscreen:
		return
	if settings.fullscreen:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	else:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)


func has_save(slot: int) -> bool:
	return FileAccess.file_exists(SLOT_PATH % slot)


## Guarda la partida. Devuelve false si no se pudo escribir.
func save_game(slot: int = current_slot) -> bool:
	# Aviso para que la escena entregue a GameState lo que solo existe como
	# objetos físicos (snacks sueltos en la mesa o el piso).
	EventBus.save_requested.emit()
	var data := {
		"version": SAVE_VERSION,
		"saved_at": Time.get_datetime_string_from_system(),
		"clock_minute": TimeManager.get_whole_minute(),
		"game": GameState.get_save_data(),
	}
	# Se escribe primero un archivo temporal y luego se renombra: si el juego
	# se cierra a mitad de escribir, la partida anterior queda intacta.
	var path := SLOT_PATH % slot
	var temp_path := path + ".tmp"
	var file := FileAccess.open(temp_path, FileAccess.WRITE)
	if file == null:
		push_error("SaveManager: no se pudo escribir %s (%s)" % [temp_path, FileAccess.get_open_error()])
		return false
	file.store_string(JSON.stringify(data, "\t"))
	file.close()
	var error := DirAccess.rename_absolute(temp_path, path)
	if error != OK:
		push_error("SaveManager: no se pudo reemplazar %s (%s)" % [path, error])
		return false
	EventBus.game_saved.emit(slot)
	return true


## Carga la partida de la ranura. Devuelve false si no existe o está dañada.
func load_game(slot: int) -> bool:
	var path := SLOT_PATH % slot
	var text := FileAccess.get_file_as_string(path)
	var data: Variant = JSON.parse_string(text)
	if not data is Dictionary:
		push_error("SaveManager: el archivo %s está dañado" % path)
		return false
	var version := int(data.get("version", 0))
	if version > SAVE_VERSION:
		push_error("SaveManager: %s es de una versión más nueva del juego" % path)
		return false
	data = _migrate(data, version)
	current_slot = slot
	GameState.apply_save_data(data["game"])
	# El reloj arranca (por si estaba detenido) y se pone en la hora guardada.
	TimeManager.start_day()
	TimeManager.set_minute(int(data.get("clock_minute", TimeManager.DAY_START_MINUTE)))
	EventBus.game_loaded.emit(slot)
	return true


func delete_save(slot: int) -> void:
	if has_save(slot):
		DirAccess.remove_absolute(SLOT_PATH % slot)


## Empieza una partida nueva en la ranura actual: borra su archivo, deja el
## estado como al inicio, reinicia el reloj y recarga la escena para que
## todo se cree de nuevo (snacks en la mesa, fichas, posición del jugador).
func new_game() -> void:
	delete_save(current_slot)
	GameState.reset_new_game()
	TimeManager.time_scale = 1.0
	TimeManager.set_paused(false)
	TimeManager.start_day()
	get_tree().reload_current_scene()


## Guarda y cierra el juego (botón «Salir al escritorio» de la pausa).
## get_tree().quit() no pasa por NOTIFICATION_WM_CLOSE_REQUEST, así que aquí
## se guarda a mano; luego se evita guardar dos veces al cerrar.
func save_and_quit() -> void:
	save_game()
	_skip_save_on_close = true
	get_tree().quit()


## Depuración: borra los archivos de TODAS las ranuras y cierra el juego sin
## guardar. Al abrirlo de nuevo empieza de cero (sin tener que buscar los
## archivos en %APPDATA%). Se cierra porque, si siguiera abierto, al salir
## se volvería a guardar la partida en curso.
func delete_all_saves_and_quit() -> void:
	for slot in range(1, SLOT_COUNT + 1):
		delete_save(slot)
	_skip_save_on_close = true
	get_tree().quit()


## Vuelve a cargar la partida guardada y recarga la escena (depuración: "volver
## al último guardado" para repetir una prueba).
func reload_saved_game() -> void:
	if has_save(current_slot) and load_game(current_slot):
		get_tree().reload_current_scene()


## Convierte datos de versiones anteriores a la actual. Hoy solo existe la
## versión 1; cuando cambie el formato, aquí se agrega cada conversión.
func _migrate(data: Dictionary, _from_version: int) -> Dictionary:
	return data
