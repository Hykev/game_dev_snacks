class_name TrayItem
extends StaticBody3D
## Una bolsa en la bandeja de la máquina (prototipo gris: una caja de color).
##
## La máquina crea unas cuantas al empezar (pool) y las muestra u oculta
## según lo que diga GameState; esta bolsa no sabe qué snack es por sí sola,
## solo su posición en la bandeja (`index`). Con la tapa abierta se puede
## señalar y, con clic, la máquina pide guardarla en el inventario.
## Va en la capa «machine_controls» (3), igual que las casillas y botones.

## Posición en la bandeja (0 = la primera que cayó). La pone la máquina.
var index := 0

var _mesh: MeshInstance3D
var _material: StandardMaterial3D
var _collision: CollisionShape3D


## Arma la bolsa (malla y colisión del tamaño `size`). Se llama una vez,
## al crearla.
func setup(item_index: int, size: Vector3, collision_layer_value: int) -> void:
	index = item_index
	collision_layer = collision_layer_value
	collision_mask = 0
	_mesh = MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	_mesh.mesh = box
	# Material propio para pintarla del color de su snack.
	_material = StandardMaterial3D.new()
	_mesh.material_override = _material
	add_child(_mesh)
	_collision = CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	_collision.shape = shape
	add_child(_collision)
	show_snack(&"")


## Muestra la bolsa con el color de `snack_id`, o la oculta (y deja de
## poder señalarse) si es &"".
func show_snack(snack_id: StringName) -> void:
	visible = snack_id != &""
	# Una bolsa oculta no debe atrapar el rayo del cursor.
	_collision.disabled = not visible
	if visible:
		_material.albedo_color = MachineSlot.color_for(snack_id)


func set_hovered(hovered: bool) -> void:
	Outline.set_enabled(_mesh, hovered)
