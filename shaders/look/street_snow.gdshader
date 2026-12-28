shader_type spatial;
// Snow on a city street: fresh where it was piled, packed and rutted where cars
// have been, scored by boards, with wet asphalt grinning through in the wheel
// tracks. COLOR.r is how fresh it is: 1 on ramps, landings and banks.
render_mode diffuse_burley;

uniform sampler2D drift_map : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D grain_map : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D noise_map : hint_default_black, repeat_enable, filter_linear_mipmap;
uniform vec3 colour : source_color = vec3(0.95, 0.90, 0.90);
uniform vec3 packed_colour : source_color = vec3(0.70, 0.67, 0.72);
uniform vec3 slush_colour : source_color = vec3(0.40, 0.37, 0.39);
uniform vec3 road_colour : source_color = vec3(0.085, 0.085, 0.095);
uniform vec3 glow_colour : source_color = vec3(0.62, 0.74, 1.0);
uniform float kerb = 7.0;
uniform float first = 10.0;
uniform float pitch = 96.0;
uniform float block = 78.0;
uniform float last = 856.0;
uniform float relief : hint_range(0.0, 3.0) = 1.5;

varying vec3 world_at;
varying vec3 world_n;
varying float fresh;

void vertex() {
	world_at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_n = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	fresh = COLOR.r;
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

// A wheel track: how deep, and which way its side leans.
vec2 track(float off, float wide) {
	float t = clamp(off / wide, -1.0, 1.0);
	return vec2(1.0 - t * t, t * (1.0 - t * t));
}

void fragment() {
	vec3 w = pow(abs(world_n), vec3(4.0));
	w /= w.x + w.y + w.z;
	float far = length(VERTEX);
	float close = 1.0 - smoothstep(6.0, 45.0, far);
	float x = world_at.x;
	float d = -world_at.z;
	float into = mod(d - first, pitch);
	float crossing = d < first || d > last ? 1.0 : smoothstep(block - 1.0, block + 1.0, into) * (1.0 - smoothstep(pitch - 1.0, pitch + 1.0, into));
	float square = d < first || d > last ? 1.0 : 0.0;
	float n1 = texture(noise_map, world_at.xz * 0.045).r;
	float n2 = texture(noise_map, world_at.xz * 0.31 + 0.3).r;
	float n3 = texture(noise_map, vec2(x * 0.8, d * 0.05)).r;

	// Two lanes down the hill, two along each side street.
	float sway = (texture(noise_map, vec2(0.13, d * 0.011)).r - 0.5) * 0.9;
	vec2 ruts = vec2(0.0);
	for (int i = 0; i < 2; i++) {
		float lane = (i == 0 ? -2.75 : 2.75) + sway * (i == 0 ? 1.0 : -0.8);
		ruts += track(x - lane - 0.78, 0.26) + track(x - lane + 0.78, 0.26);
		float cut = float(i) * 5.6 + 6.2 + block;
		vec2 side = track(into - cut - 0.78, 0.26) + track(into - cut + 0.78, 0.26);
		ruts += side * crossing * (1.0 - square) * smoothstep(5.0, 9.0, abs(x)) * vec2(1.0, 0.0);
	}
	float road = 1.0 - smoothstep(kerb - 1.3, kerb - 0.2, abs(x));
	float drivable = max(road, crossing) * (1.0 - fresh) * (1.0 - square * 0.75);
	ruts *= drivable * smoothstep(0.28, 0.55, n2 * 0.5 + n3 * 0.6);

	// Thin lines from boards that went before.
	float score = 0.0;
	for (int i = 0; i < 4; i++) {
		float k = float(i);
		float line = sin(d * (0.055 + 0.013 * k) + k * 2.1) * (2.0 + k * 0.7) + (k - 1.5) * 0.8;
		float slope_ = abs(cos(d * (0.055 + 0.013 * k) + k * 2.1));
		score += (1.0 - smoothstep(0.03, 0.10 + 0.05 * slope_, abs(x - line))) * 0.5;
	}
	score *= close * (1.0 - fresh * 0.7);

	vec3 bump = relief_of(drift_map, world_at / 3.1, w) * mix(0.35, 0.85, max(fresh, 1.0 - drivable));
	bump += relief_of(grain_map, world_at / 0.9, w) * 0.55 * close;
	vec3 n = normalize(world_n + bump * relief + vec3(ruts.y, 0.0, 0.0) * 0.9 * close);
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);

	float hollow = clamp(0.5 - bump.y * 1.4 + (0.9 - n.y) * 0.8, 0.0, 1.0);
	float packed_ = clamp(hollow * 0.5 + (n1 - 0.5) * 0.5 + drivable * 0.42, 0.0, 1.0);
	vec3 c = mix(colour, packed_colour, packed_);
	c = mix(c, slush_colour, clamp(ruts.x * 0.75 + drivable * smoothstep(0.50, 0.85, n2) * 0.30, 0.0, 0.85));
	c *= 1.0 - score * 0.16;
	float bare = smoothstep(0.62, 0.80, ruts.x * 0.52 + n2 * 0.52 + (n3 - 0.5) * 0.3) * drivable;
	c = mix(c, road_colour, bare * 0.85);
	// Grit and footprints along the pavement.
	float walk = (1.0 - road) * (1.0 - fresh) * (1.0 - smoothstep(11.0, 13.0, abs(x)));
	c *= 1.0 - walk * (1.0 - square) * 0.20 * smoothstep(0.42, 0.7, texture(noise_map, world_at.xz * 1.3).r * 0.55 + texture(noise_map, world_at.zx * 0.47 + 0.2).r * 0.45);
	ALBEDO = c;
	ROUGHNESS = mix(mix(0.80, 0.55, clamp(ruts.x, 0.0, 1.0) * 0.8), 0.22, bare);
	SPECULAR = 0.35;

	// Crystals: one per cell, lit only when it happens to face the eye.
	vec3 cell = floor(world_at * 210.0);
	float glint = step(0.9965, hash(cell)) * step(0.72, hash(cell + floor(CAMERA_POSITION_WORLD * 5.0))) * (1.0 - bare);
	EMISSION = vec3(1.0, 0.86, 0.74) * glint * 0.35 * (1.0 - smoothstep(2.0, 14.0, far)) * mix(0.4, 1.0, fresh);
	BACKLIGHT = glow_colour * 0.16 * (1.0 - bare);
}
