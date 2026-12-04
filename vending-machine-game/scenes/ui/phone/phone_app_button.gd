class_name PhoneAppButton
extends VBoxContainer
## Un ícono de app en la pantalla de inicio del teléfono: cuadro de color
## con esquinas redondas (o el ícono en pixel art, si tiene) y el nombre
## abajo, como en un iPhone.
##
## Cada app es una instancia de esta escena en phone_screen.tscn: el nombre,
## el color y el ícono se cambian en el Inspector, sin código.

## Se tocó la app. Lleva el id para que la pantalla sepa cuál abrir.
signal opened(app_id: StringName)

## Id interno de la app (fitbro, bancruel…); lo usará cada app al existir.
@export var app_id: StringName = &""
@export var app_name := "App"
## Color del cuadro mientras no haya ícono dibujado.
@export var color := Color(0.4, 0.4, 0.4)
## Ícono en pixel art (opcional). Si está, tapa el color.
@export var icon: Texture2D = null

@onready var _icon_button: Button = %IconButton
@onready var _name_label: Label = %NameLabel


func _ready() -> void:
	_name_label.text = app_name
	_icon_button.icon = icon
	# Un estilo por estado: normal, encima (más claro) y presionado (más
	# oscuro), para que se note al tocar.
	_icon_button.add_theme_stylebox_override(&"normal", _make_style(color))
	_icon_button.add_theme_stylebox_override(&"hover", _make_style(color.lightened(0.2)))
	_icon_button.add_theme_stylebox_override(&"pressed", _make_style(color.darkened(0.25)))
	_icon_button.add_theme_stylebox_override(&"focus", _make_style(color.lightened(0.2)))
	_icon_button.pressed.connect(func() -> void: opened.emit(app_id))


func _make_style(fill: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.set_corner_radius_all(7)
	return style
