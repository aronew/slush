shader_type spatial;
render_mode cull_disabled;
// Torn diagonal bands in black, bone and coral.

void fragment() {
	vec2 p = UV;
	float rough_edge = sin(p.x * 90.0) * 0.012 + sin(p.x * 37.0 + p.y * 21.0) * 0.022;
	float band = fract((p.y + p.x * 0.9 + rough_edge) * 2.1);
	vec3 colour = vec3(0.030, 0.031, 0.034);
	colour = mix(colour, vec3(0.72, 0.68, 0.61), step(0.42, band) * step(band, 0.66));
	colour = mix(colour, vec3(0.86, 0.21, 0.10), step(0.70, band) * step(band, 0.90));
	if (!FRONT_FACING) {
		colour = mix(vec3(0.72, 0.68, 0.61), vec3(0.86, 0.21, 0.10), step(0.5, fract(p.y * 1.3 + p.x)));
	}
	ALBEDO = colour;
	ROUGHNESS = 0.32;
	CLEARCOAT = 0.4;
}
