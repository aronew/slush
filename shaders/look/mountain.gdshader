shader_type spatial;
// Real terrain. Snow lies where it is not too steep, rock shows where it is.

uniform sampler2D rock_map : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D noise_map : hint_default_black, repeat_enable, filter_linear_mipmap;
uniform sampler2D drift_map : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform vec3 snow : source_color = vec3(0.83, 0.86, 0.93);
uniform vec3 rock : source_color = vec3(0.36, 0.35, 0.375);
uniform float rock_slope : hint_range(0.2, 2.0) = 1.02;

varying vec3 world_at;
varying vec3 world_n;
varying float sun_seen;

void vertex() {
	world_at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_n = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	vec3 n = normalize(world_n);
	float slope = length(n.xz) / max(n.y, 0.05);
	float far = length(VERTEX);
	float big = texture(noise_map, world_at.xz / 1700.0).r - 0.5;
	float mid = texture(noise_map, (world_at.xz + world_at.y * 0.7) / 260.0).r - 0.5;
	float tiny = texture(noise_map, vec2(world_at.x + world_at.z, world_at.y * 1.6) / 62.0).r - 0.5;
	float ridge = COLOR.g * 2.0 - 1.0;
	float bare = smoothstep(rock_slope, rock_slope + 0.42,
			slope + ridge * 0.75 + big * 0.25 + mid * 0.35 + tiny * 0.62);
	bare *= smoothstep(110.0, 420.0, world_at.y);
	vec3 stone = rock * (0.55 + 1.3 * texture(rock_map, vec2(world_at.x + world_at.z, world_at.y) / 90.0).g);
	ALBEDO = mix(snow * mix(0.62, 1.06, smoothstep(-0.7, 0.5, ridge)), stone, bare);
	// Woods too far off to be drawn as trees.
	float wood = smoothstep(0.25, 0.75, COLOR.b + mid * 0.7 + tiny * 0.9) * smoothstep(250.0, 1200.0, far);
	ALBEDO = mix(ALBEDO, vec3(0.115, 0.135, 0.165) * (0.7 + 1.1 * (tiny + 0.5)), wood * 0.72);
	AO = mix(0.72, 1.0, smoothstep(-0.8, 0.3, ridge));
	sun_seen = COLOR.r;
	vec3 bump = vec3(mid + tiny, 0.0, tiny - mid) * mix(0.35, 1.0, bare) * smoothstep(300.0, 2000.0, far);
	vec3 near_bump = texture(drift_map, world_at.xz / 14.0).rbg * 2.0 - 1.0;
	bump += vec3(near_bump.x, 0.0, near_bump.z) * 0.5 * (1.0 - smoothstep(200.0, 900.0, far));
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(n + bump), 0.0)).xyz);
	ROUGHNESS = 0.9;
	SPECULAR = 0.2;
}

void light() {
	// The ridges' own shadows, worked out ahead of time.
	float facing = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	DIFFUSE_LIGHT += facing * ATTENUATION * LIGHT_COLOR * sun_seen / PI * 2.2;
}
