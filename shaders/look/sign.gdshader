shader_type spatial;
// One picture out of a sheet of them, chosen by each instance's custom data, lit
// by its own lamps. On dark signs the lettering glows like tube light.
render_mode cull_disabled;

uniform sampler2D sheet : source_color, filter_linear_mipmap_anisotropic;
uniform vec2 grid = vec2(2.0, 12.0);
uniform float lit = 0.42;
uniform float neon = 1.6;

varying flat float pick;

void vertex() {
	pick = INSTANCE_CUSTOM.r;
}

void fragment() {
	float i = floor(pick * 255.0 + 0.5);
	vec2 cell = vec2(mod(i, grid.x), mod(floor(i / grid.x), grid.y));
	vec3 c = texture(sheet, (cell + clamp(UV, 0.004, 0.996)) / grid).rgb;
	vec3 back = textureLod(sheet, (cell + vec2(0.03, 0.5)) / grid, 3.0).rgb;
	float dark = 1.0 - smoothstep(0.02, 0.10, dot(back, vec3(0.3, 0.59, 0.11)));
	float tube = smoothstep(0.10, 0.45, max(c.r, max(c.g, c.b))) * dark;
	ALBEDO = c * 0.8;
	ROUGHNESS = 0.55;
	SPECULAR = 0.3;
	EMISSION = c * (lit * (1.0 - dark * 0.5) + tube * neon);
}
