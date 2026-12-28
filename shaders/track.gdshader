shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled;
// A pressed groove: darker in the middle, a lit lip on each side.

varying float press;

void vertex() {
	press = COLOR.r;
}

void fragment() {
	float side = UV.x * 2.0 - 1.0;
	float groove = 1.0 - smoothstep(0.62, 0.95, abs(side));
	vec3 across = normalize(dFdx(UV.x) * dFdx(VERTEX) + dFdy(UV.x) * dFdy(VERTEX) + vec3(1e-6));
	NORMAL = normalize(NORMAL + across * side * 0.75 * smoothstep(0.35, 0.9, abs(side)));
	ALBEDO = mix(vec3(0.70, 0.75, 0.86), vec3(0.34, 0.41, 0.58), groove * press);
	ROUGHNESS = mix(0.8, 0.55, groove);
	SPECULAR = 0.35;
	ALPHA = (1.0 - smoothstep(0.86, 1.0, abs(side))) * mix(0.18, 0.95, press);
}
