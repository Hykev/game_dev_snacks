class_name MachineButton
extends StaticBody3D
## Un botón físico de la máquina: las teclas del teclado y el de pagar ($).
##
## No hace nada por sí solo: la máquina ve qué botón señala el cursor y, al
## hacer clic, lee su `action` (y `symbol`) para decidir qué pasa. Así
## agregar un botón es poner otro nodo y elegir su acción en el Inspector.
## Va en la capa «machine_controls» (3), igual que las casillas.

## Qué hace al presionarlo: &"type" (escribe `symbol`), &"backspace"
## (borra el último), &"add" (+: agrega la casilla tecleada al carrito),
## &"confirm" ($: termina la compra o usa el código tecleado) o
## &"tray_flap" (abre o cierra la tapa de la bandeja).
@export var action: StringName = &"type"
## Lo que escribe (una letra A–E o un número). Solo para &"type".
@export var symbol: String = ""

@onready var _mesh: MeshInstance3D = $MeshInstance3D
@onready var _label: Label3D = get_node_or_null("Label3D")


func _ready() -> void:
	# Las teclas generadas muestran su símbolo; $ trae su propio texto.
	if _label != null and symbol != "":
		_label.text = symbol


func set_hovered(hovered: bool) -> void:
	Outline.set_enabled(_mesh, hovered)


## Cambia el texto del botón (ej. la tapa: «BANDEJA (3)»). Lo decide la
## máquina; el botón solo lo muestra.
func set_label_text(text: String) -> void:
	if _label != null:
		_label.text = text
