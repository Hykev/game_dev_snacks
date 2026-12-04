class_name PhoneScreen
extends Control
## Lo que se dibuja en la pantalla del teléfono (2D, en pixel art).
##
## Vive dentro de un SubViewport chico (180×390 px) cuya imagen se pega
## como textura en la pantalla del modelo 3D. Por eso todo aquí se diseña
## a esa resolución: cada píxel de este Control es un píxel del teléfono.
##
## Tres páginas:
## - Bloqueo: la hora grande y el día. Es lo que se ve al asomarse el
##   teléfono en la esquina; reemplaza al reloj del HUD (GDD 11).
## - Inicio: la cuadrícula de apps.
## - App: por ahora una página vacía con el nombre de la app y «Inicio».

@onready var _status_time: Label = %StatusTime
@onready var _lock_page: Control = %LockPage
@onready var _big_clock: Label = %BigClock
@onready var _day_label: Label = %DayLabel
@onready var _home_page: Control = %HomePage
@onready var _app_grid: GridContainer = %AppGrid
@onready var _app_page: Control = %AppPage
@onready var _app_title: Label = %AppTitle
@onready var _home_button: Button = %HomeButton


func _ready() -> void:
	for app in _app_grid.get_children():
		if app is PhoneAppButton:
			(app as PhoneAppButton).opened.connect(_open_app.bind(app))
	_home_button.pressed.connect(_show_home)
	# La hora y el día llegan por señales (la UI no pregunta cada frame).
	EventBus.clock_changed.connect(_refresh_clock.unbind(1))
	EventBus.day_started.connect(_refresh_clock.unbind(1))
	EventBus.game_loaded.connect(_refresh_clock.unbind(1))
	_refresh_clock()
	set_unlocked(false)


## Guardado (asomándose): pantalla de bloqueo. En la mano: inicio.
func set_unlocked(unlocked: bool) -> void:
	_lock_page.visible = not unlocked
	# La hora chica de arriba solo con el teléfono desbloqueado (en el
	# bloqueo ya está la grande).
	_status_time.visible = unlocked
	if unlocked:
		_show_home()
	else:
		_home_page.hide()
		_app_page.hide()


func _show_home() -> void:
	_app_page.hide()
	_home_page.show()


## TEMPORAL: cada app tendrá su propia escena (FitBro, BanCruel…). Por
## ahora solo se abre una página vacía con su nombre.
func _open_app(_app_id: StringName, app: PhoneAppButton) -> void:
	_app_title.text = app.app_name
	_home_page.hide()
	_app_page.show()


func _refresh_clock() -> void:
	var clock_text := TimeManager.get_clock_text()
	_status_time.text = clock_text
	_big_clock.text = clock_text
	_day_label.text = tr("Día %d") % GameState.day
