extends CanvasLayer
## El teléfono del protagonista (GDD 11 «El teléfono»).
##
## Siempre es un modelo 3D. Guardado, se asoma en la esquina de abajo a la
## derecha y deja ver la hora (pantalla de bloqueo); con Tab sube al frente,
## el fondo se pone borroso y el ratón queda libre para tocar las apps.
##
## Cómo está armado:
## - El modelo vive en su propio mundo 3D (PhoneViewport, con
##   own_world_3d) con su propia cámara, dibujado encima del juego. Así
##   nunca atraviesa paredes ni cambia con la cámara del jugador (mesa,
##   máquina…), y el fondo borroso puede ir entre el juego y el teléfono.
## - La pantalla es 2D: PhoneScreen se dibuja en ScreenViewport (180×390,
##   pixel art) y esa imagen se pega como textura en la malla Screen.
## - Para tocar las apps, cada evento del ratón se convierte en un punto de
##   la pantalla 3D (rayo de la cámara contra el plano de Screen) y se
##   reenvía a ScreenViewport, que lo trata como un clic normal en su UI.
##
## Quién manda: el jugador decide cuándo se saca y se guarda (modo PHONE);
## este nodo solo se anima según player_mode_changed. Un clic fuera de la
## pantalla pide guardarlo con EventBus.phone_put_away_requested.

## Duración de la animación al sacarlo o guardarlo.
const MOVE_SECONDS := 0.22

@onready var _blur: ColorRect = %Blur
@onready var _phone: Node3D = %Phone
@onready var _peek_pose: Marker3D = %PeekPose
@onready var _open_pose: Marker3D = %OpenPose
@onready var _camera: Camera3D = %PhoneCamera
@onready var _screen_mesh: MeshInstance3D = %Screen
@onready var _screen_viewport: SubViewport = %ScreenViewport
@onready var _screen: PhoneScreen = %PhoneScreen

var _is_open := false
var _tween: Tween


func _ready() -> void:
	# La textura de la pantalla es la imagen viva de ScreenViewport. Se pone
	# por código porque una ViewportTexture en la escena necesita rutas
	# relativas frágiles.
	var material := _screen_mesh.material_override as StandardMaterial3D
	material.albedo_texture = _screen_viewport.get_texture()
	_phone.transform = _peek_pose.transform
	_blur.hide()
	EventBus.player_mode_changed.connect(_on_player_mode_changed)


func _on_player_mode_changed(mode: int) -> void:
	var open := mode == Player.Mode.PHONE
	if open != _is_open:
		_set_open(open)


## Sube el teléfono al frente (abierto) o lo regresa a la esquina.
func _set_open(open: bool) -> void:
	_is_open = open
	_screen.set_unlocked(open)
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_tween = create_tween().set_parallel()
	var pose := _open_pose if open else _peek_pose
	_tween.tween_property(_phone, "transform", pose.transform, MOVE_SECONDS) \
			.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	# El borroso aparece y se va con el mismo ritmo.
	_blur.show()
	_tween.tween_property(_blur, "modulate:a", 1.0 if open else 0.0, MOVE_SECONDS) \
			.from(0.0 if open else 1.0)
	if not open:
		_tween.chain().tween_callback(_blur.hide)


# --- Tocar la pantalla ---

## Va en _input (antes que la UI y que el jugador) para quedarse con los
## clics mientras el teléfono está en la mano.
func _input(event: InputEvent) -> void:
	if not _is_open or not (event is InputEventMouse):
		return
	get_viewport().set_input_as_handled()
	# Mientras se mueve no se puede apuntar bien: se ignora.
	if _tween != null and _tween.is_running():
		return
	var mouse_event := event as InputEventMouse
	var pixel: Variant = _screen_pixel_at(mouse_event.position)
	if pixel == null:
		# Clic fuera de la pantalla: guardar el teléfono.
		if event is InputEventMouseButton and (event as InputEventMouseButton).pressed:
			EventBus.phone_put_away_requested.emit()
		return
	# Copia del evento con la posición en píxeles de la pantalla del teléfono.
	var screen_event := mouse_event.duplicate() as InputEventMouse
	screen_event.position = pixel
	screen_event.global_position = pixel
	_screen_viewport.push_input(screen_event, true)


## Píxel de la pantalla del teléfono bajo `screen_position` (coordenadas de
## la ventana), o null si el rayo no cae en la pantalla.
func _screen_pixel_at(screen_position: Vector2) -> Variant:
	var origin := _camera.project_ray_origin(screen_position)
	var direction := _camera.project_ray_normal(screen_position)
	var xform := _screen_mesh.global_transform
	# La malla es un QuadMesh: un plano que mira hacia su +Z local.
	var plane := Plane(xform.basis.z.normalized(), xform.origin)
	var hit: Variant = plane.intersects_ray(origin, direction)
	if hit == null:
		return null
	var local: Vector3 = xform.affine_inverse() * (hit as Vector3)
	var size := (_screen_mesh.mesh as QuadMesh).size
	# De metros en el plano a 0..1 (arriba a la izquierda = 0, 0).
	var uv := Vector2(local.x / size.x + 0.5, 0.5 - local.y / size.y)
	if uv.x < 0.0 or uv.x > 1.0 or uv.y < 0.0 or uv.y > 1.0:
		return null
	return uv * Vector2(_screen_viewport.size)
