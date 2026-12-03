class_name ActionKey
extends RefCounted
## Nombre legible de la tecla de una acción del Input Map (ej. «E», «Q»),
## para mostrarlo en pistas y botones. Lo comparten el HUD y los menús, así
## la tecla que se muestra siempre es la que de verdad está configurada.


## Devuelve el nombre de la primera tecla de `action` («?» si no tiene).
## Si la acción usa "physical keycode" (posición de la tecla), lo convierte
## a la letra real según la distribución del teclado del jugador.
static func name_of(action: StringName) -> String:
	for event in InputMap.action_get_events(action):
		if event is InputEventKey:
			var key_event := event as InputEventKey
			var keycode := key_event.keycode
			if keycode == KEY_NONE:
				keycode = DisplayServer.keyboard_get_keycode_from_physical(key_event.physical_keycode)
			# Respaldo: si no se pudo traducir, usar la posición física tal cual.
			if keycode == KEY_NONE:
				keycode = key_event.physical_keycode
			return OS.get_keycode_string(keycode)
	return "?"
