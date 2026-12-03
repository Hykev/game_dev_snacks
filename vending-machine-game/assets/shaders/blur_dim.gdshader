// Fondo borroso y oscuro para menús encima del juego (carrusel de tazos).
//
// Lee lo que ya está dibujado en pantalla (el mundo y el HUD, que van en
// capas de abajo) desde una copia más chica (mipmap): cada nivel es la
// mitad de resolución, así que ya se ve borroso. Promediar 9 muestras
// alrededor suaviza los cuadros que dejaría un mipmap solo. Es barato:
// sirve en una gráfica integrada.
shader_type canvas_item;

uniform sampler2D screen_texture : hint_screen_texture, filter_linear_mipmap;
// Qué tan borroso (nivel de mipmap; 0 = nítido).
uniform float blur_amount : hint_range(0.0, 6.0) = 2.5;
// Cuánto brillo conserva (0 = negro, 1 = igual): además de borroso, oscuro.
uniform float brightness : hint_range(0.0, 1.0) = 0.45;

void fragment() {
	vec2 step_size = SCREEN_PIXEL_SIZE * exp2(blur_amount);
	vec3 color = vec3(0.0);
	for (int x = -1; x <= 1; x++) {
		for (int y = -1; y <= 1; y++) {
			vec2 uv = SCREEN_UV + vec2(float(x), float(y)) * step_size;
			color += textureLod(screen_texture, uv, blur_amount).rgb;
		}
	}
	COLOR = vec4(color / 9.0 * brightness, 1.0);
}
