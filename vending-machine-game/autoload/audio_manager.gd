extends Node
## AudioManager: reproduce música y efectos.
##
## Música por capas (caminar, mesa, racha de suerte), un pool de
## reproductores para efectos que suenan seguido (bocados) y buses de
## volumen para el menú de opciones.
##
## No hace: decidir CUÁNDO sonar. Responde a llamadas o señales de otros.

# Los sonidos llegan después; por ahora solo maneja el volumen de los buses
# (default_bus_layout.tres: Master, Music, SFX, Voice, UI).


func _ready() -> void:
	# SaveManager es el autoload anterior: las opciones ya están cargadas.
	EventBus.settings_changed.connect(_apply_volumes)
	_apply_volumes()


## Pone cada bus al volumen elegido en Opciones. En 0 queda en silencio.
func _apply_volumes() -> void:
	for bus in GameSettings.BUSES:
		var index := AudioServer.get_bus_index(bus)
		if index < 0:
			push_warning("AudioManager: falta el bus '%s' en default_bus_layout.tres" % bus)
			continue
		AudioServer.set_bus_volume_linear(index, SaveManager.settings.get_volume(bus))
