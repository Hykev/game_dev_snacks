class_name MachineSlot
extends StaticBody3D
## Una casilla de la máquina (A1…E4): muestra su snack detrás del vidrio,
## su precio y cuántos quedan (GDD 5.1).
##
## No guarda estado: lee de GameState si está activa y cuánto stock tiene.
## La máquina la crea, le asigna su snack con setup() y le pide refresh()
## cuando cambia el stock. El clic lo maneja la máquina, no la casilla.
##
## Es un cuerpo en la capa «machine_controls» (3) para que el cursor de la
## máquina la encuentre sin chocar con el jugador.

# Colores del prototipo gris (el modelo final traerá su propio envase).
const LOCKED_COLOR := Color(0.14, 0.14, 0.16)
const SOLD_OUT_COLOR := Color(0.3, 0.3, 0.32)

## Código de la casilla, ej. "A1".
var code := ""
## Snack de esta casilla, o null si la casilla está vacía (aún sin contenido).
var snack: SnackData = null

@onready var _mesh: MeshInstance3D = $SnackMesh
@onready var _label: Label3D = $Label3D

# Material propio: cada casilla tiene su color.
var _material := StandardMaterial3D.new()


func _ready() -> void:
	_mesh.material_override = _material


## Asigna código y snack. Llamar después de agregarla al árbol.
func setup(slot_code: String, slot_snack: SnackData) -> void:
	code = slot_code
	snack = slot_snack
	refresh()


## ¿Se puede agregar al carrito? (tiene snack, está activa y queda stock).
func is_available() -> bool:
	return snack != null and GameState.is_snack_unlocked(snack.id) and GameState.get_stock(snack.id) > 0


## Vuelve a leer de GameState si está activa y cuánto queda.
func refresh() -> void:
	if snack == null:
		_mesh.visible = false
		_label.text = code
		return
	_mesh.visible = true
	if not GameState.is_snack_unlocked(snack.id):
		_material.albedo_color = LOCKED_COLOR
		_label.text = "%s\n%s" % [code, tr("BLOQUEADO")]
	elif GameState.get_stock(snack.id) <= 0:
		_material.albedo_color = SOLD_OUT_COLOR
		_label.text = "%s · %s\n%s" % [code, tr("AGOTADO"), snack.display_name]
	else:
		# Dos líneas para no taparse con la fila de abajo: «A1 · $5 · ×4»
		# (×4 = quedan 4) y el nombre. La pantalla grande da el detalle.
		_material.albedo_color = color_for(snack.id)
		_label.text = "%s · $%d · ×%d\n%s" % [code, snack.price,
				GameState.get_stock(snack.id), snack.display_name]


## Contorno mientras el cursor la señala (solo si tiene snack).
func set_hovered(hovered: bool) -> void:
	Outline.set_enabled(_mesh, hovered and snack != null)


## Color fijo por snack, sacado de su id, para distinguirlos en el
## prototipo gris (también lo usa la bandeja). Se irá con los modelos finales.
static func color_for(snack_id: StringName) -> Color:
	var hue := float(absi(hash(snack_id)) % 360) / 360.0
	return Color.from_hsv(hue, 0.55, 0.85)
