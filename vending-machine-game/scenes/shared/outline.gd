class_name Outline
extends RefCounted
## Enciende o apaga el contorno amarillo de un objeto 3D (hover).
##
## Lo comparten la mesa (snacks) y la máquina (casillas y botones), así el
## resaltado se ve igual en todo el juego. Usa `material_overlay`: una
## pasada extra sobre TODAS las superficies del modelo sin tocar su propio
## material. Hay un material compartido por cada `depth_offset` distinto.

const _SHADER := preload("res://assets/shaders/outline.gdshader")

# depth_offset -> ShaderMaterial. Se crean la primera vez que se piden.
static var _materials: Dictionary[float, ShaderMaterial] = {}


## `depth_offset`: metros que el contorno se acerca a la cámara para que
## no lo tape lo que el objeto tiene pegado debajo (ver outline.gdshader).
## Solo para objetos gruesos, como los snacks.
static func set_enabled(geometry: GeometryInstance3D, enabled: bool, depth_offset: float = 0.0) -> void:
	if geometry == null:
		return
	geometry.material_overlay = _material_for(depth_offset) if enabled else null


static func _material_for(depth_offset: float) -> ShaderMaterial:
	if not _materials.has(depth_offset):
		var material := ShaderMaterial.new()
		material.shader = _SHADER
		material.set_shader_parameter(&"depth_offset", depth_offset)
		_materials[depth_offset] = material
	return _materials[depth_offset]
