shader_type spatial;
// Groomed snow: corduroy running downhill, soft mottling, a little sparkle.

uniform vec3 lit : source_color = vec3(0.86, 0.88, 0.93);
uniform vec3 packed : source_color = vec3(0.70, 0.75, 0.85);
uniform float groom_spacing = 0.11;
uniform float groom_depth = 0.34;
uniform float sparkle = 1.0;

varying vec3 world;
varying vec3 world_normal;

float hash(vec2 p) {
	p = fract(p * vec2(234.34, 435.345));
	p += dot(p, p + 34.23);
	return fract(p.x * p.y);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x),
			mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = NORMAL;
}

void fragment() {
	vec2 p = world.xz;
	float broad = noise(p * vec2(0.22, 0.09));
	float mid = noise(p * vec2(1.3, 0.7) + 17.0);
	float fine = noise(p * 6.0);
	float tone = broad * 0.45 + mid * 0.35 + fine * 0.20;

	// Fade the ridges out before they get smaller than a pixel.
	float phase = p.x / groom_spacing + (broad - 0.5) * 1.2;
	float ridge_fade = 1.0 - smoothstep(0.25, 0.7, fwidth(phase));
	float groomed = 1.0 - smoothstep(14.0, 20.0, abs(p.x));
	float ridge = cos(phase * TAU) * ridge_fade * groomed * mix(0.45, 1.0, mid);

	float grain_fade = 1.0 - smoothstep(0.1, 0.6, fwidth(p.y) * 6.0);
	float bump_x = (noise((p + vec2(0.05, 0.0)) * 6.0) - fine) * grain_fade;
	float bump_z = (noise((p + vec2(0.0, 0.05)) * 6.0) - fine) * grain_fade;

	vec3 n = normalize(world_normal + vec3(ridge * groom_depth - bump_x * 0.9, 0.0, -bump_z * 0.9));
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);

	ALBEDO = mix(packed, lit, smoothstep(0.2, 0.75, tone));
	ROUGHNESS = 0.82;
	SPECULAR = 0.35;

	// Single crystals that catch the sun as you move past.
	vec2 cell = floor(p * 70.0);
	float crystal = hash(cell);
	float sparkle_fade = 1.0 - smoothstep(0.3, 1.2, fwidth(p.x) * 70.0);
	float glint = pow(max(0.0, dot(VIEW, normalize(NORMAL + (vec3(hash(cell + 3.1),
			hash(cell + 7.7), hash(cell + 1.3)) - 0.5) * 1.3))), 60.0);
	EMISSION = vec3(1.0, 0.86, 0.75) * step(0.93, crystal) * glint * sparkle * sparkle_fade * 1.6;

	// Light bleeds a little through snow, so shadows turn blue and not black.
	BACKLIGHT = vec3(0.10, 0.12, 0.17);
}
