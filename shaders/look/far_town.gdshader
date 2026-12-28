shader_type spatial;
// Buildings too far off to model: a box with rows of windows worked out from
// where they are, some lit, and snow on the roof. INSTANCE colour is the wall.

uniform sampler2D noise_map : hint_default_black, repeat_enable, filter_linear_mipmap;
uniform vec3 lamp : source_color = vec3(1.0, 0.60, 0.28);
uniform vec3 snow_colour : source_color = vec3(0.80, 0.78, 0.84);
uniform vec2 cell = vec2(2.7, 3.3);
uniform float power = 1.5;

varying vec3 world_at;
varying vec3 world_n;
varying flat vec4 wall;
varying flat vec3 middle;

void vertex() {
	world_at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_n = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	wall = COLOR;
	middle = MODEL_MATRIX[3].xyz;
}

float hash(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

void fragment() {
	bool side = abs(world_n.x) > abs(world_n.z);
	vec2 p = vec2(side ? world_at.z - middle.z : world_at.x - middle.x, world_at.y - middle.y) / cell;
	vec2 id = floor(p);
	vec2 q = abs(fract(p) - 0.5);
	float soft = max(fwidth(p.x), fwidth(p.y));
	float pane = (1.0 - smoothstep(0.24 - soft, 0.24 + soft, q.x)) * (1.0 - smoothstep(0.30 - soft, 0.30 + soft, q.y));
	pane = mix(pane, 0.28, smoothstep(0.35, 0.9, soft));
	float salt = floor(middle.x * 3.1) + floor(middle.z * 1.7) * 13.0;
	float r = hash(id + salt);
	float on = step(0.62, r);
	on = mix(on, 0.38, smoothstep(0.5, 1.2, soft));
	vec3 light = lamp * mix(0.35, 1.3, hash(id + salt + 40.0));
	float top = smoothstep(0.6, 0.9, world_n.y);
	float grime = texture(noise_map, world_at.xz * 0.02 + world_at.y * 0.03).r;
	vec3 c = wall.rgb * (0.75 + 0.5 * grime);
	c = mix(c, vec3(0.03, 0.035, 0.045), pane);
	ALBEDO = mix(c, snow_colour, top);
	ROUGHNESS = mix(mix(0.9, 0.15, pane), 0.85, top);
	SPECULAR = 0.3;
	EMISSION = light * pane * on * power * (1.0 - top);
}
