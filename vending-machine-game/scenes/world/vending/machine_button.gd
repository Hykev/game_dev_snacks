class_name MachineButton
extends StaticBody3D
## Un botón físico de la máquina (OK y, en el paso del teclado, los números).
##
## No hace nada por sí solo: la máquina ve qué botón señala el cursor y, al
## hacer clic, lee su `action` para decidir qué pasa. Así agregar un botón
## es poner otro nodo en la escena y elegir su acción en el Inspector.
## Va en la capa «machine_controls» (3), igual que las casillas.

## Qué hace al presionarlo, ej. &"confirm" (pagar).
@export var action: StringName = &"confirm"

@onready var _mesh: MeshInstance3D = $MeshInstance3D


func set_hovered(hovered: bool) -> void:
	Outline.set_enabled(_mesh, hovered)
