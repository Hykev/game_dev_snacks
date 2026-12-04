class_name SettingSlider
extends HBoxContainer
## Una fila de Opciones: nombre, deslizador y el valor en texto («80 %»).
##
## Se reutiliza para cada volumen y la sensibilidad: en la escena de
## Opciones solo se cambia el texto y el rango en el Inspector.

## Se movió el deslizador (no se emite al cargar el valor con set_value).
signal value_changed(value: float)

## Texto a la izquierda («Música», «Sensibilidad»…).
@export var label_text := "":
	set(value):
		label_text = value
		if is_node_ready():
			_name_label.text = value
@export var min_value := 0.0
@export var max_value := 100.0
@export var step := 5.0
## Lo que se muestra después del número.
@export var suffix := " %"

@onready var _name_label: Label = %NameLabel
@onready var _slider: HSlider = %Slider
@onready var _value_label: Label = %ValueLabel


func _ready() -> void:
	_name_label.text = label_text
	_slider.min_value = min_value
	_slider.max_value = max_value
	_slider.step = step
	_slider.value_changed.connect(_on_slider_value_changed)
	_update_value_label()


## Pone el valor sin avisar (al abrir Opciones con lo guardado).
func set_value(value: float) -> void:
	_slider.set_value_no_signal(value)
	_update_value_label()


func get_value() -> float:
	return _slider.value


## Para el control: al abrir Opciones el foco empieza aquí.
func focus_slider() -> void:
	_slider.grab_focus()


func _on_slider_value_changed(value: float) -> void:
	_update_value_label()
	value_changed.emit(value)


func _update_value_label() -> void:
	_value_label.text = "%d%s" % [roundi(_slider.value), suffix]
