class_name TazoPile
extends RefCounted
## Las cuentas de cómo se apilan los tazos en la bandeja, sin física.
##
## Los tazos no caen ni se empujan: se colocan «a mano». Cada uno descansa
## sobre lo más alto que tenga debajo: el fondo de la bandeja, un snack o
## los tazos anteriores con los que se encima. Todo es en coordenadas de la
## bandeja: `spot` = (x, z) sobre el fondo, alturas en metros desde el fondo.
##
## Son funciones estáticas sin nodos (principio 5): fáciles de probar.

## Grosor del disco visible.
const THICKNESS := 0.01
# Dos tazos se enciman si sus centros están a menos de este tanto de dos
# radios (1.0 = apenas se tocan). Un poco menos para que rozarse de lado
# no levante al nuevo un centímetro entero.
const OVERLAP := 0.95


## Sobre qué descansa un tazo en `spot`: el índice del tazo anterior más
## alto que se encima con él, o -1 si nada lo levanta más que
## `floor_height` (fondo o snack). `spots` y `tops` van a la par (uno por
## tazo). Sirve para saber si un tazo está, aunque sea de lejos, sobre un
## snack.
static func support_index(spot: Vector2, radius: float, floor_height: float,
		spots: Array[Vector2], tops: Array[float]) -> int:
	var best := -1
	var best_top := floor_height
	for i in spots.size():
		if spot.distance_to(spots[i]) < radius * 2.0 * OVERLAP and tops[i] > best_top:
			best = i
			best_top = tops[i]
	return best


## Altura de la cara de abajo de un tazo en `spot`: lo más alto entre
## `floor_height` (fondo o snack) y la cara de arriba de cada tazo anterior
## que se encime con él.
static func base_for(spot: Vector2, radius: float, floor_height: float,
		spots: Array[Vector2], tops: Array[float]) -> float:
	var support := support_index(spot, radius, floor_height, spots, tops)
	return floor_height if support < 0 else tops[support]


## Altura del centro de un tazo con su cara de abajo en `base`, inclinado
## `tilt` radianes: medio grosor más lo que sube su borde al inclinarse.
static func center_for(base: float, radius: float, tilt: float) -> float:
	return base + THICKNESS * 0.5 + radius * sin(tilt)


## Altura de la cara de arriba (aproximada: la del centro) para apilar encima.
static func top_for(base: float, radius: float, tilt: float) -> float:
	return base + THICKNESS + radius * sin(tilt)
