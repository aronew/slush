shader_type spatial;
// Dark needles with snow settled on whatever faces up.

varying vec3 world_normal;
varying vec3 world;

void vertex() {
	world_normal = normalize(mat3(MODEL_MATRIX) * NORMAL);
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float patchy = sin(world.x * 5.0) * sin(world.y * 4.0 + 1.0) * sin(world.z * 5.0);
	float snow = smoothstep(0.34, 0.56, world_normal.y + patchy * 0.18);
	ALBEDO = mix(vec3(0.022, 0.044, 0.046), vec3(0.74, 0.78, 0.86), snow * 0.8);
	ROUGHNESS = 0.92;
	SPECULAR = 0.2;
}
