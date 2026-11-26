class_name SecretCodeData
extends Resource
## Un código secreto que se teclea en la máquina (GDD 13: easter eggs).
##
## Cada código es un .tres en res://data/secret_codes/. Agregar uno nuevo =
## crear otro .tres; no se toca código. Los códigos se esconden por el
## apartamento (notas, pósters, comerciales de la TV…) para premiar explorar.
##
## Solo se pueden usar las teclas de la máquina: letras A–E y números 0–9.
##
## Pendiente: la recompensa de cada código (snack de «Sabor Misterioso»,
## tazo de la página Secretos…) y recordar cuáles ya encontró el jugador.

@export_group("Identidad")
## Clave única y corta (ej. &"debe"). Para el guardado y los logros.
@export var id: StringName
## Lo que se teclea, en mayúsculas (ej. "DEBE"). Solo A–E y 0–9.
@export var code: String

@export_group("Efecto")
## Lo que dice la pantalla de la máquina al teclearlo.
@export_multiline var message: String

@export_group("Notas de diseño")
## Dónde está escondido en el apartamento (solo para el equipo; no se
## muestra en el juego).
@export var hiding_place: String
