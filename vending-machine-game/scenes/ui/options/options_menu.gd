class_name OptionsMenu
extends PanelContainer
## Pantalla de Opciones (GDD 11): volumen por canal, ratón y pantalla.
##
## Es un panel suelto para poder reusarlo en la pausa, en el menú principal
## y en la app Ajustes del teléfono. No guarda copia de las opciones: lee
## y cambia `SaveManager.settings` directamente.
##
## Cada cambio se aplica al momento (se oye el volumen nuevo mientras se
## mueve el deslizador) y el archivo se escribe una sola vez, al volver.

## Se cerró con «Volver» (o Esc desde quien lo contiene).
signal closed()

@onready var _master_slider: SettingSlider = %MasterSlider
@onready var _music_slider: SettingSlider = %MusicSlider
@onready var _sfx_slider: SettingSlider = %SfxSlider
@onready var _voice_slider: SettingSlider = %VoiceSlider
@onready var _ui_slider: SettingSlider = %UiSlider
@onready var _sensitivity_slider: SettingSlider = %SensitivitySlider
@onready var _invert_check: CheckBox = %InvertCheck
@onready var _fullscreen_check: CheckBox = %FullscreenCheck
@onready var _back_button: Button = %BackButton

# Qué deslizador mueve cada bus de audio.
var _volume_sliders: Dictionary[StringName, SettingSlider] = {}


func _ready() -> void:
	hide()
	_volume_sliders = {
		&"Master": _master_slider,
		&"Music": _music_slider,
		&"SFX": _sfx_slider,
		&"Voice": _voice_slider,
		&"UI": _ui_slider,
	}
	for bus in _volume_sliders:
		_volume_sliders[bus].value_changed.connect(_on_volume_changed.bind(bus))
	_sensitivity_slider.value_changed.connect(_on_sensitivity_changed)
	_invert_check.toggled.connect(_on_invert_toggled)
	_fullscreen_check.toggled.connect(_on_fullscreen_toggled)
	_back_button.pressed.connect(close)
	# Con el juego dentro del editor (pestaña «Game») la ventana es del
	# editor y Godot ignora la pantalla completa. Se desactiva para no
	# parecer roto; en el juego exportado o abierto aparte sí funciona.
	if Engine.is_embedded_in_editor():
		_fullscreen_check.disabled = true
		_fullscreen_check.tooltip_text = tr("No disponible con el juego dentro del editor")


## Muestra el panel con los valores actuales.
func open() -> void:
	var settings := SaveManager.settings
	for bus in _volume_sliders:
		# Los deslizadores van de 0 a 100; las opciones, de 0 a 1.
		_volume_sliders[bus].set_value(settings.get_volume(bus) * 100.0)
	_sensitivity_slider.set_value(settings.mouse_sensitivity * 100.0)
	_invert_check.set_pressed_no_signal(settings.invert_mouse_y)
	_fullscreen_check.set_pressed_no_signal(settings.fullscreen)
	show()
	_master_slider.focus_slider()


## Guarda en disco y avisa a quien lo abrió.
func close() -> void:
	if not visible:
		return
	SaveManager.save_settings()
	hide()
	closed.emit()


func _on_volume_changed(value: float, bus: StringName) -> void:
	SaveManager.settings.set_volume(bus, value / 100.0)
	SaveManager.apply_settings()


func _on_sensitivity_changed(value: float) -> void:
	SaveManager.settings.mouse_sensitivity = value / 100.0
	SaveManager.apply_settings()


func _on_invert_toggled(pressed: bool) -> void:
	SaveManager.settings.invert_mouse_y = pressed
	SaveManager.apply_settings()


func _on_fullscreen_toggled(pressed: bool) -> void:
	SaveManager.settings.fullscreen = pressed
	SaveManager.apply_settings()
