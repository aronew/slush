shader_type spatial;
// A lit room behind glass: warm lamps, darker furniture low down, the odd dim
// pane, and the dusk sky sliding over the front.

uniform sampler2D noise_map : hint_default_black, repeat_enable, filter_linear_mipmap;
uniform vec3 lamp : source_color = vec3(1.0, 0.56, 0.22);
uniform vec3 wall : source_color = vec3(0.62, 0.25, 0.08);
uniform float power = 1.25;

varying vec3 world_at;

void vertex() {
	world_at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void fragment() {
	vec2 room = floor(vec2(world_at.x + world_at.z, world_at.y) / vec2(2.6, 3.1));
	float busy = hash(room);
	vec2 uv = vec2(UV.x, 1.0 - UV.y);
	float ceiling = smoothstep(0.35, 1.0, uv.y);
	vec2 spot = vec2(0.25 + 0.5 * hash(room + 3.0), 0.72 + 0.16 * hash(room + 7.0));
	float lamps = exp(-dot((uv - spot) * vec2(3.0, 5.0), (uv - spot) * vec2(3.0, 5.0)) * 2.2);
	float things = texture(noise_map, vec2(world_at.x + world_at.z, world_at.y * 0.6) * 0.42).r;
	float shade = smoothstep(0.38, 0.62, things + uv.y * 0.35);
	vec3 inside = wall * (0.25 + 0.75 * ceiling) * mix(0.35, 1.0, shade) + lamp * lamps * 1.6;
	inside *= mix(0.25, 1.15, smoothstep(0.08, 0.55, busy));
	ALBEDO = vec3(0.015);
	ROUGHNESS = 0.08;
	SPECULAR = 0.6;
	EMISSION = inside * power;
}
