class_name TazoBody
extends StaticBody3D
## Un tazo en la bandeja de tazos de la mesa (prototipo gris: un disco del
## color de su rareza).
##
## No usa física propia: es una superficie sólida. Los snacks pueden caer y
## quedarse encima, pero nunca lo mueven. Dónde va lo decide TazoTray
## (colocado «a mano», apilado con TazoPile); este nodo solo guarda su
## lugar y se mueve hasta él con una animación corta.
##
## No guarda estado del juego: qué tazos hay lo decide GameState.

## Id del tazo que representa (lo usa la bandeja para emparejarlo con GameState).
var tazo_id: StringName = &""
## Lugar (x, z) sobre el fondo de la bandeja. No cambia: si lo de abajo se
## va, el tazo solo baja.
var spot := Vector2.ZERO
## Inclinación en radianes (pequeña, para que el montón no se vea perfecto).
var tilt := 0.0
## Si quedó encima de un snack (la bandeja estaba tapada): el snack, dónde
## estaba y a qué altura quedó su cara de arriba. Si el snack se mueve, el
## tazo cae a la bandeja.
var support_snack: SnackBody = null
var support_snack_position := Vector3.ZERO
var support_height := 0.0
## Altura actual de su cara de abajo (la calcula la bandeja).
var base := 0.0

@onready var _mesh: MeshInstance3D = $MeshInstance3D
@onready var _label: Label3D = $Label3D

# Material propio para pintar cada tazo de su color de rareza.
var _material := StandardMaterial3D.new()
# El tazo que muestra. Se guarda porque la bandeja puede llamar show_tazo
# antes de que el cuerpo entre al árbol (espera su turno para colocarse).
var _tazo: TazoData
var _move_tween: Tween


func _ready() -> void:
	_mesh.material_override = _material
	# El código solo se ve al señalarlo: con decenas de tazos, tantas
	# etiquetas encima taparían todo.
	_label.hide()
	if _tazo != null:
		_apply_tazo()


## Pinta el disco según `tazo`. Se puede llamar antes de agregarlo al árbol.
func show_tazo(tazo: TazoData) -> void:
	_tazo = tazo
	tazo_id = tazo.id
	if is_node_ready():
		_apply_tazo()


## Lleva el centro del disco a la altura `center_y` (coordenadas de la
## bandeja) en `seconds` (0 = de golpe). Al colocarlo se ve como si alguien
## lo bajara; al quitarle lo de abajo, como si cayera.
func move_to_height(center_y: float, seconds: float) -> void:
	if _move_tween != null:
		_move_tween.kill()
	if seconds <= 0.0:
		position.y = center_y
		return
	_move_tween = create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_move_tween.tween_property(self, "position:y", center_y, seconds)


## Contorno y código mientras el cursor lo señala.
func set_hovered(hovered: bool) -> void:
	Outline.set_enabled(_mesh, hovered)
	_label.visible = hovered


func _apply_tazo() -> void:
	_material.albedo_color = TazoData.get_rarity_color(_tazo.rarity)
	_label.text = _tazo.code
