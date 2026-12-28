shader_type spatial;
// Concrete, timber, steel and paint: a scanned material plus wear, damp and
// snow that settles on whatever faces up. UVs are in metres.

uniform sampler2D colour_map : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D normal_map : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D rough_map : hint_default_white, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D noise_map : hint_default_black, repeat_enable, filter_linear_mipmap;
uniform vec3 tint : source_color = vec3(1.0);
uniform float saturation : hint_range(0.0, 2.0) = 1.0;
uniform float contrast : hint_range(0.0, 3.0) = 1.0;
uniform float metres = 2.0;
uniform bool turned = false;
uniform float normal_depth : hint_range(0.0, 3.0) = 1.0;
uniform float rough_low : hint_range(0.0, 1.0) = 0.4;
uniform float rough_high : hint_range(0.0, 1.0) = 0.95;
uniform float metal : hint_range(0.0, 1.0) = 0.0;
uniform float stains : hint_range(0.0, 1.0) = 0.5;
uniform float dusting : hint_range(0.0, 1.0) = 0.6;
uniform vec3 snow_colour : source_color = vec3(0.86, 0.88, 0.93);
uniform bool painted = false;      // times each instance's own colour

varying vec3 world_at;
varying vec3 world_up;
varying vec3 paint;

void vertex() {
	world_at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_up = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	paint = painted ? pow(COLOR.rgb, vec3(2.2)) : vec3(1.0);
}

void fragment() {
	vec2 uv = (turned ? UV.yx : UV) / metres;
	vec3 c = texture(colour_map, uv).rgb;
	float grey = dot(c, vec3(0.3, 0.59, 0.11));
	c = mix(vec3(grey), c, saturation);
	c = max(vec3(0.0), (c - 0.35) * contrast + 0.35) * tint * paint;
	float rough = texture(rough_map, uv).r;

	// Rain streaks and damp patches, bigger than the scan repeats.
	vec2 wall = vec2(world_at.x + world_at.z, world_at.y);
	float streak = texture(noise_map, vec2(wall.x * 0.55, wall.y * 0.06)).r;
	float patchy = texture(noise_map, wall * 0.11 + 0.37).r;
	float steep = 1.0 - abs(world_up.y);
	float damp = smoothstep(0.42, 0.75, mix(patchy, streak * 0.6 + patchy * 0.4, steep)) * stains;
	c *= mix(1.0, 0.52, damp);
	rough = mix(rough_low, rough_high, rough) * mix(1.0, 0.72, damp);

	// Snow dust caught on ledges and in the texture.
	float hold = texture(noise_map, world_at.xz * 0.9 + world_at.y * 0.4).r * 0.6
			+ texture(noise_map, world_at.xz * 4.0 + world_at.y * 2.0).r * 0.4;
	float dust = smoothstep(0.55, 0.80, world_up.y * 0.55 + hold * 0.55) * step(0.15, world_up.y) * dusting;
	dust = max(dust, smoothstep(0.66, 0.82, hold) * 0.25 * dusting);
	ALBEDO = mix(c, snow_colour, dust);
	ROUGHNESS = mix(rough, 0.85, dust);
	METALLIC = metal * (1.0 - dust);
	SPECULAR = 0.18;
	NORMAL_MAP = texture(normal_map, uv).rgb;
	NORMAL_MAP_DEPTH = normal_depth * (1.0 - dust * 0.6);
}
