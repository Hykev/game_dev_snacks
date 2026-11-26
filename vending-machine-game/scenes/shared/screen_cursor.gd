class_name ScreenCursor
extends RefCounted
## El cursor de las estaciones con cámara fija (mesa y máquina).
##
## Es el ÚNICO lugar que lee la posición del ratón para ellas: todo lo demás
## pide aquí "dónde está el cursor" o "qué hay debajo". Cuando haya soporte
## de control, solo este archivo cambia (un cursor virtual movido con el
## stick) y la mesa y la máquina siguen igual (GDD 10, principio 7).


## Posición del cursor en pantalla. Hoy es el ratón; mañana, un cursor
## virtual para control.
static func get_screen_position(viewport: Viewport) -> Vector2:
	return viewport.get_mouse_position()


## Lanza un rayo desde `camera` por donde está el cursor y devuelve el primer
## cuerpo que toca en las capas `collision_mask` (diccionario vacío si nada).
## Solo cuerpos, no áreas. Usa el motor de física: llamarlo solo desde
## _physics_process.
static func pick(camera: Camera3D, collision_mask: int, length: float) -> Dictionary:
	var screen_pos := get_screen_position(camera.get_viewport())
	var from := camera.project_ray_origin(screen_pos)
	var to := from + camera.project_ray_normal(screen_pos) * length
	var query := PhysicsRayQueryParameters3D.create(from, to, collision_mask)
	query.collide_with_areas = false
	return camera.get_world_3d().direct_space_state.intersect_ray(query)
