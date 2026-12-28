shader_type spatial;
// Distant firs: two crossed cards of a rendered tree, lit as if they were round.
render_mode cull_disabled, diffuse_burley, specular_disabled;

uniform sampler2D cards : source_color, repeat_disable, filter_linear_mipmap;
uniform vec3 tint : source_color = vec3(1.25, 1.35, 1.5);
uniform float cut : hint_range(0.0, 1.0) = 0.38;

varying flat float pick;
varying vec3 round_n;

void vertex() {
	pick = INSTANCE_CUSTOM.x;
	vec3 out_from = (MODEL_MATRIX * vec4(VERTEX.x, 0.0, VERTEX.z, 0.0)).xyz;
	vec3 to_eye = normalize(CAMERA_POSITION_WORLD - (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz);
	round_n = normalize(normalize(out_from + 1e-4) * 0.9 + vec3(0.0, 0.55, 0.0) + to_eye * 0.35);
	UV.x = (UV.x + pick) * 0.25;
}

void fragment() {
	vec4 c = texture(cards, UV);
	float far = length(VERTEX);
	ALPHA = c.a;
	// Mips thin the needles out, so ask for less of them far away.
	ALPHA_SCISSOR_THRESHOLD = mix(cut, 0.07, smoothstep(80.0, 1500.0, far));
	ALBEDO = c.rgb * tint * mix(0.55, 1.0, UV.y * -0.6 + 1.0);
	ROUGHNESS = 1.0;
	NORMAL = normalize((VIEW_MATRIX * vec4(round_n, 0.0)).xyz);
}
