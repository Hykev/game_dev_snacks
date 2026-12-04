class_name GameSettings
extends RefCounted
## Opciones del jugador (GDD 11 «Opciones»): volumen por canal, ratón y
## pantalla.
##
## No son parte de la partida: valen igual para las 3 ranuras, por eso no
## viven en GameState sino en `SaveManager.settings`, que las guarda en su
## propio archivo (user://settings.cfg).
##
## Esta clase solo guarda los valores y sabe pasarlos a/desde un ConfigFile.
## Aplicarlos lo hace cada dueño: AudioManager los volúmenes, el jugador el
## ratón y SaveManager la ventana, al recibir EventBus.settings_changed.

## Buses de audio con volumen propio (los mismos de default_bus_layout.tres).
## Master es el volumen general.
const BUSES: Array[StringName] = [&"Master", &"Music", &"SFX", &"Voice", &"UI"]

## Volumen de cada bus, de 0 (silencio) a 1 (completo).
var bus_volumes: Dictionary[StringName, float] = {
	&"Master": 1.0,
	&"Music": 0.8,
	&"SFX": 1.0,
	&"Voice": 1.0,
	&"UI": 1.0,
}
## Multiplica la sensibilidad base del jugador (1 = la de la escena).
var mouse_sensitivity := 1.0
## Mirar arriba al mover el ratón hacia abajo (como en los simuladores).
var invert_mouse_y := false
var fullscreen := false


func get_volume(bus: StringName) -> float:
	return bus_volumes.get(bus, 1.0)


func set_volume(bus: StringName, volume: float) -> void:
	bus_volumes[bus] = clampf(volume, 0.0, 1.0)


## Escribe los valores en `config` (secciones audio, controls y video).
func save_to(config: ConfigFile) -> void:
	for bus in BUSES:
		config.set_value("audio", bus, get_volume(bus))
	config.set_value("controls", "mouse_sensitivity", mouse_sensitivity)
	config.set_value("controls", "invert_mouse_y", invert_mouse_y)
	config.set_value("video", "fullscreen", fullscreen)


## Lee los valores de `config`. Lo que falte (archivo viejo o editado a
## mano) se queda con su valor por defecto.
func load_from(config: ConfigFile) -> void:
	for bus in BUSES:
		set_volume(bus, float(config.get_value("audio", bus, get_volume(bus))))
	mouse_sensitivity = clampf(float(config.get_value("controls", "mouse_sensitivity", mouse_sensitivity)), 0.1, 5.0)
	invert_mouse_y = bool(config.get_value("controls", "invert_mouse_y", invert_mouse_y))
	fullscreen = bool(config.get_value("video", "fullscreen", fullscreen))
