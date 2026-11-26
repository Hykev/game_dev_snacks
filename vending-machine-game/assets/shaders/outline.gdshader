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

void vertex() {
	VERTEX *= 1.0 + outline_scale;
}

void fragment() {
	ALBEDO = outline_color.rgb;
}
