class_name TazoBody
extends StaticBody3D
## Un tazo en la bandeja de tazos de la mesa (prototipo gris: un disco del
## color de su rareza).
##
## No usa física propia: es una superficie sólida. Los snacks pueden caer y
## quedarse encima, pero nunca lo mueven. Dónde va lo decide TazoTray
## (cae en un lugar al azar y se apila con TazoPile); este nodo guarda su
## pose y anima la caída: acelera como con gravedad, se endereza en el aire
## y, al tocar, se inclina sobre el borde de lo que lo sostiene.
##
## Solo es sólido para los snacks cuando está quieto y descansa sobre el
## fondo de la bandeja (o sobre tazos que sí). Encima de un snack o
## mientras cae, los snacks lo atraviesan: así al agarrar un snack tapado
## de tazos, los tazos lo cruzan y caen a la bandeja sin empujarlo contra
## la mesa.
##
## No guarda estado del juego: qué tazos hay lo decide GameState.

# Capa «tazos» (capa 4 = valor 8): la que chocan los snacks (su máscara es 9).
const SOLID_LAYER := 8
# Capa «tazo_pick» (capa 5 = valor 16): siempre puesta, para que el cursor
# lo pueda señalar aunque no sea sólido.
const PICK_LAYER := 16
# Capa de los snacks, para saber si alguno ocupa su lugar.
const SNACK_MASK := 1
# Gravedad de la caída animada (m/s²). Menos que la real (9.8) para que se
# alcance a ver caer.
const FALL_GRAVITY := 6.0
# Al tocar, lo que tarda en inclinarse sobre el borde que lo sostiene.
const TIP_SECONDS := 0.09

## Id del tazo que representa (lo usa la bandeja para emparejarlo con GameState).
var tazo_id: StringName = &""
## Cómo queda apoyado (lugar, altura, inclinación; lo calcula la bandeja
## con TazoPile). El lugar no cambia: si lo de abajo se va, solo baja.
var pose := TazoPile.Pose.new()
## Giro sobre sí mismo, al azar, para que no todos miren igual.
var yaw := 0.0
## Si quedó encima de un snack (la bandeja estaba tapada): el snack, dónde
## estaba y a qué altura quedó su cara de arriba. Si el snack se mueve, el
## tazo cae a la bandeja.
var support_snack: SnackBody = null
var support_snack_position := Vector3.ZERO
var support_height := 0.0
## Si descansa sobre un snack, directamente o sobre tazos que lo están (lo
## decide la bandeja). Así no es sólido: el snack se puede sacar.
var on_snack := false:
	set(value):
		on_snack = value
		_update_solid()

@onready var _mesh: MeshInstance3D = $MeshInstance3D
@onready var _label: Label3D = $Label3D
@onready var _shape: CollisionShape3D = $CollisionShape3D

# Material propio para pintar cada tazo de su color de rareza.
var _material := StandardMaterial3D.new()
# El tazo que muestra. Se guarda porque la bandeja puede llamar show_tazo
# antes de que el cuerpo entre al árbol (espera su turno para colocarse).
var _tazo: TazoData
var _move_tween: Tween
# Mientras baja a su lugar no es sólido (cae a través de los snacks).
var _moving := false


func _ready() -> void:
	_mesh.material_override = _material
	# El código solo se ve al señalarlo: con decenas de tazos, tantas
	# etiquetas encima taparían todo.
	_label.hide()
	if _tazo != null:
		_apply_tazo()
	_update_solid()


## Pinta el disco según `tazo`. Se puede llamar antes de agregarlo al árbol.
func show_tazo(tazo: TazoData) -> void:
	_tazo = tazo
	tazo_id = tazo.id
	if is_node_ready():
		_apply_tazo()


## Lo hace caer desde donde está hasta su `pose` (la que ya le puso la
## bandeja): primero cae plano acelerando hasta donde toca, enderezándose
## en el aire; luego se inclina sobre el borde que lo sostiene. Mientras se
## mueve no es sólido (cae a través de los snacks).
func fall_to_pose() -> void:
	if _move_tween != null:
		_move_tween.kill()
	_set_moving(true)
	var flat_rotation := Quaternion(Basis(Vector3.UP, yaw))
	var final_rotation := Quaternion(TazoPile.basis_for(pose, yaw))
	var flat_center := TazoPile.center_height(pose.flat_base, 0.0)
	var final_center := TazoPile.center_height(pose.base, pose.tilt)
	_move_tween = create_tween()
	var drop := position.y - flat_center
	if drop > 0.001:
		# Caída libre: con aceleración constante, t = raíz(2·altura / g), y
		# EASE_IN cuadrático es justo esa curva (lento al inicio, rápido al final).
		var seconds := sqrt(2.0 * drop / FALL_GRAVITY)
		_move_tween.tween_property(self, "position:y", flat_center, seconds) 				.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		_move_tween.parallel().tween_property(self, "quaternion", flat_rotation, seconds)
	# Al tocar: se inclina (si su centro cuelga fuera de lo que lo sostiene).
	_move_tween.tween_property(self, "position:y", final_center, TIP_SECONDS) 			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_move_tween.parallel().tween_property(self, "quaternion", final_rotation, TIP_SECONDS) 			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_move_tween.finished.connect(_set_moving.bind(false))


## Contorno y código mientras el cursor lo señala.
func set_hovered(hovered: bool) -> void:
	Outline.set_enabled(_mesh, hovered)
	_label.visible = hovered


func _set_moving(moving: bool) -> void:
	_moving = moving
	_update_solid()


## Deja de ser sólido de inmediato si no debe serlo. Si debe serlo, espera
## al siguiente frame de física (_physics_process): ahí revisa que ningún
## snack ocupe su lugar, porque aparecer sólido dentro de un snack lo
## empujaría (y podría hundirlo en la mesa).
func _update_solid() -> void:
	if on_snack or _moving:
		collision_layer = PICK_LAYER
		set_physics_process(false)
	elif collision_layer != PICK_LAYER | SOLID_LAYER:
		set_physics_process(true)


## Solo corre mientras espera volverse sólido: lo hace en cuanto ningún
## snack ocupa su lugar (si hay uno, sigue esperando a que se quite).
func _physics_process(_delta: float) -> void:
	if not _snack_inside():
		collision_layer = PICK_LAYER | SOLID_LAYER
		set_physics_process(false)


## ¿Algún snack se encima con este disco?
func _snack_inside() -> bool:
	var params := PhysicsShapeQueryParameters3D.new()
	params.shape = _shape.shape
	params.transform = _shape.global_transform
	params.collision_mask = SNACK_MASK
	# Toca la mesa (también capa 1): se busca entre varios resultados.
	for hit in get_world_3d().direct_space_state.intersect_shape(params, 8):
		if hit["collider"] is SnackBody:
			return true
	return false


func _apply_tazo() -> void:
	_material.albedo_color = TazoData.get_rarity_color(_tazo.rarity)
	_label.text = _tazo.code
