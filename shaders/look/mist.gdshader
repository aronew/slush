shader_type spatial;
// Fine powder hanging in the air: a soft ragged puff that always faces the eye.
render_mode blend_mix, depth_draw_never, cull_disabled, shadows_disabled, specular_disabled;

uniform sampler2D noise_map : hint_default_black, repeat_enable, filter_linear_mipmap;
uniform sampler2D depth_map : hint_depth_texture, filter_nearest;
uniform vec3 colour : source_color = vec3(0.88, 0.85, 0.87);
instance uniform float pick = 0.0;
instance uniform float thick = 0.2;

void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float rag = texture(noise_map, UV * 0.32 + pick * 7.0).r * 0.7 + texture(noise_map, UV * 1.1 + pick * 3.0).r * 0.5;
	float body = smoothstep(1.0, 0.1, length(p) + (0.6 - rag) * 0.9);
	vec4 behind = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, texture(depth_map, SCREEN_UV).r, 1.0);
	float gap = VERTEX.z - behind.z / behind.w;
	ALPHA = body * thick * smoothstep(0.0, 0.25, gap) * smoothstep(0.7, 1.6, -VERTEX.z);
	ALBEDO = colour;
	NORMAL = normalize(vec3(p.x, -p.y, 0.8));
	BACKLIGHT = vec3(0.5, 0.45, 0.45);
}
