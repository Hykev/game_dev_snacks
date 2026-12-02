class_name TazoBody
extends RigidBody3D
## Un tazo físico en la bandeja de tazos de la mesa (prototipo gris: un
## disco del color de su rareza).
##
## Cae con física real y se puede empujar con los snacks (es satisfactorio
## moverlos), pero no se sale de la bandeja: unas paredes invisibles en la
## capa «tazo_walls» solo lo detienen a él, y su gravedad es más fuerte que
## la de los snacks para que no salte.
##
## No guarda estado del juego: qué tazos hay lo decide GameState; la mesa
## crea o borra estos cuerpos para que coincidan. Tampoco se agarra: el
## clic sobre él lo maneja la mesa (por ahora abre su carta).

## Id del tazo que representa (lo usa la mesa para emparejarlo con GameState).
var tazo_id: StringName = &""

@onready var _mesh: MeshInstance3D = $MeshInstance3D
@onready var _label: Label3D = $Label3D

# Material propio para pintar cada tazo de su color de rareza.
var _material := StandardMaterial3D.new()


func _ready() -> void:
	_mesh.material_override = _material
	# El código solo se ve al señalarlo: con decenas de tazos, tantas
	# etiquetas encima taparían todo.
	_label.hide()


## Pinta el disco según `tazo`. Se llama al crearlo, antes de soltarlo.
func show_tazo(tazo: TazoData) -> void:
	tazo_id = tazo.id
	_material.albedo_color = TazoData.get_rarity_color(tazo.rarity)
	_label.text = tazo.code


## Contorno y código mientras el cursor lo señala.
func set_hovered(hovered: bool) -> void:
	Outline.set_enabled(_mesh, hovered)
	_label.visible = hovered
