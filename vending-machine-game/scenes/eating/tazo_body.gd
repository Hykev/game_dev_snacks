class_name TazoBody
extends RigidBody3D
## Un tazo físico en la bandeja de tazos de la mesa (prototipo gris: un
## disco del color de su rareza).
##
## Cae con física real y se puede empujar con los snacks (es satisfactorio
## moverlos), pero no se sale de la bandeja: unas paredes invisibles en la
## capa «tazo_walls» solo lo detienen a él.
##
## Su colisión (1.8 cm) es más gruesa que el disco que se ve (1 cm): Jolt
## deja que los cuerpos se encimen unos milímetros, y en un disco tan
## delgado eso se notaba (se hundían en la mesa y entre ellos). Con el margen,
## lo encimado queda dentro de la colisión y el disco visible no se atraviesa.
##
## Equilibrio entre «se mueve» y «no tiembla» (medido con un snack que cae
## sobre 50 tazos): pesa lo mismo que un snack (150 g) y tiene freno lineal
## y angular (2 y 3), así un golpe lo mueve unos cm pero no sale disparado.
## Además, en project.godot los cuerpos se duermen si se mueven a menos de
## 8 cm/s (sleep_velocity_threshold): sin eso, un snack apoyado encima del
## montón lo hacía temblar sin parar.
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
# El tazo que muestra. Se guarda porque la mesa puede llamar show_tazo antes
# de que el cuerpo entre al árbol (espera su turno para caer).
var _tazo: TazoData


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


## Contorno y código mientras el cursor lo señala.
func set_hovered(hovered: bool) -> void:
	Outline.set_enabled(_mesh, hovered)
	_label.visible = hovered


func _apply_tazo() -> void:
	_material.albedo_color = TazoData.get_rarity_color(_tazo.rarity)
	_label.text = _tazo.code
