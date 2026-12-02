// Contorno (outline) para resaltar lo que señala el cursor (GDD 5.1 y 5.3).
//
// Técnica "casco invertido": se dibuja el mismo modelo un poco más grande,
// de un solo color y mostrando solo sus caras de atrás (cull_front). El
// modelo normal tapa el centro y solo se ve el borde que sobresale.
//
// Se agranda desde el centro del objeto (no a lo largo de las normales):
// funciona bien con los cubos del prototipo. Con los modelos finales, que
// tienen normales suaves, se puede cambiar a VERTEX += NORMAL * ancho.
shader_type spatial;
render_mode unshaded, cull_front;

uniform vec4 outline_color : source_color = vec4(1.0, 0.85, 0.2, 1.0);
// Cuánto más grande que el objeto (0.08 = 8 %).
uniform float outline_scale = 0.08;
// Metros que se acerca el contorno a la cámara (0 = nada). Como el casco
// es más grande que el objeto, por abajo se mete en lo que tenga debajo
// (un snack sobre un tazo); acercándolo, gana a lo que esté a menos de esa
// distancia. Solo para objetos gruesos: en uno delgado el casco acercado
// taparía su propia cara.
uniform float depth_offset = 0.0;

void vertex() {
	VERTEX *= 1.0 + outline_scale;
	// Se mueve sobre la línea que va a la cámara: en pantalla queda en el
	// mismo lugar y del mismo tamaño; solo cambia su profundidad.
	// OJO: si el shader escribe POSITION (aunque sea dentro de un if), Godot
	// ya no calcula la posición normal; por eso se escribe SIEMPRE (con
	// depth_offset = 0 da la posición de siempre).
	vec3 view_position = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	view_position += normalize(-view_position) * depth_offset;
	POSITION = PROJECTION_MATRIX * vec4(view_position, 1.0);
}

void fragment() {
	ALBEDO = outline_color.rgb;
}
