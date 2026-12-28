shader_type spatial;
// Striped canvas. The instance's colour is one stripe, bone is the other.
render_mode cull_disabled;

uniform vec3 pale : source_color = vec3(0.90, 0.86, 0.80);

varying vec3 dye;

void vertex() {
	dye = pow(COLOR.rgb, vec3(2.2));
}

void fragment() {
	float edge = fwidth(UV.x);
	float band = smoothstep(0.25 - edge, 0.25 + edge, abs(fract(UV.x) - 0.5));
	ALBEDO = mix(dye, pale, band) * 0.85;
	ROUGHNESS = 0.9;
	SPECULAR = 0.2;
	BACKLIGHT = ALBEDO * 0.55;
}
