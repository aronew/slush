shader_type spatial;
// Settled snow: two sizes of scanned relief, soft light bleeding through the
// edges, and a few crystals that catch the sun.
render_mode diffuse_burley;

uniform sampler2D drift_map : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D grain_map : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D noise_map : hint_default_black, repeat_enable, filter_linear_mipmap;
uniform vec3 colour : source_color = vec3(0.95, 0.90, 0.90);
uniform vec3 packed_colour : source_color = vec3(0.66, 0.62, 0.68);
uniform vec3 glow_colour : source_color = vec3(0.62, 0.74, 1.0);
uniform float drift_metres = 3.1;
uniform float grain_metres = 0.9;
uniform float relief : hint_range(0.0, 3.0) = 1.7;
uniform float sparkle : hint_range(0.0, 4.0) = 1.0;

varying vec3 world_at;
varying vec3 world_n;

void vertex() {
	world_at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_n = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

vec3 relief_of(sampler2D map, vec3 p, vec3 w) {
	vec2 a = texture(map, p.zy).rg * 2.0 - 1.0;
	vec2 b = texture(map, p.xz).rg * 2.0 - 1.0;
	vec2 c = texture(map, p.xy).rg * 2.0 - 1.0;
	return vec3(0.0, a.y, a.x) * w.x + vec3(b.x, 0.0, b.y) * w.y + vec3(c.x, c.y, 0.0) * w.z;
}

float hash(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.x + p.y) * p.z);
}

void fragment() {
	vec3 w = pow(abs(world_n), vec3(4.0));
	w /= w.x + w.y + w.z;
	float far = length(VERTEX);
	float close = 1.0 - smoothstep(6.0, 45.0, far);
	vec3 bump = relief_of(drift_map, world_at / drift_metres, w) * 0.8;
	bump += relief_of(grain_map, world_at / grain_metres, w) * 0.55 * close;
	vec3 n = normalize(world_n + bump * relief);
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);

	float broad = texture(noise_map, world_at.xz * 0.045).r;
	float hollow = clamp(0.5 - bump.y * 1.4 + (0.9 - n.y) * 0.8, 0.0, 1.0);
	ALBEDO = mix(colour, packed_colour, clamp(hollow * 0.55 + (broad - 0.5) * 0.5, 0.0, 1.0));
	ROUGHNESS = 0.78;
	SPECULAR = 0.35;

	// Crystals: one per cell, lit only when it happens to face the eye.
	vec3 cell = floor(world_at * 210.0);
	float glint = step(0.9965, hash(cell)) * step(0.72, hash(cell + floor(CAMERA_POSITION_WORLD * 5.0)));
	ROUGHNESS = mix(ROUGHNESS, 0.12, glint * close);
	EMISSION = vec3(1.0, 0.86, 0.74) * glint * sparkle * 0.35 * (1.0 - smoothstep(2.0, 14.0, far));
	BACKLIGHT = glow_colour * 0.16;
}
