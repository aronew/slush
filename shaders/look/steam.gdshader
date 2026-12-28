shader_type spatial;
// Steam from a grate or a chimney: ragged puffs that face the eye and thin out.
render_mode blend_mix, depth_draw_never, cull_disabled, shadows_disabled, specular_disabled;

uniform sampler2D noise_map : hint_default_black, repeat_enable, filter_linear_mipmap;
uniform sampler2D depth_map : hint_depth_texture, filter_nearest;
uniform vec3 colour : source_color = vec3(0.86, 0.82, 0.83);

varying flat float salt;

void vertex() {
	float size = length(MODEL_MATRIX[0].xyz);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0] * size, INV_VIEW_MATRIX[1] * size, INV_VIEW_MATRIX[2] * size, MODEL_MATRIX[3]);
	salt = fract(float(INSTANCE_ID) * 0.377);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float rag = texture(noise_map, UV * 0.30 + salt * 7.0).r * 0.7 + texture(noise_map, UV * 0.9 + salt * 3.0 - TIME * 0.02).r * 0.5;
	float body = smoothstep(1.0, 0.0, length(p) + (0.6 - rag) * 1.0);
	vec4 behind = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, texture(depth_map, SCREEN_UV).r, 1.0);
	float gap = VERTEX.z - behind.z / behind.w;
	ALPHA = body * COLOR.a * smoothstep(0.0, 0.5, gap) * smoothstep(0.8, 3.0, -VERTEX.z);
	ALBEDO = colour;
	NORMAL = normalize(vec3(p.x, -p.y, 0.8));
	BACKLIGHT = vec3(0.55, 0.45, 0.42);
}
