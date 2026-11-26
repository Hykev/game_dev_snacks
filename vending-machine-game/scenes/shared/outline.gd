class_name Outline
extends RefCounted
## Enciende o apaga el contorno amarillo de un objeto 3D (hover).
##
## Lo comparten la mesa (snacks) y la máquina (casillas y botones), así el
## resaltado se ve igual en todo el juego. Usa `material_overlay`: una
## pasada extra sobre TODAS las superficies del modelo sin tocar su propio
## material, y un solo material compartido por todos los objetos.

const _SHADER := preload("res://assets/shaders/outline.gdshader")

# Se crea una sola vez, la primera vez que se usa.
static var _material: ShaderMaterial


static func set_enabled(geometry: GeometryInstance3D, enabled: bool) -> void:
	if geometry == null:
		return
	if _material == null:
		_material = ShaderMaterial.new()
		_material.shader = _SHADER
	geometry.material_overlay = _material if enabled else null
