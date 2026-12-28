shader_type spatial;
// Shell fabric. Vertex colour: r = folds (dark in, light out), g = seams,
// b = where snow would catch.
render_mode diffuse_burley;

uniform vec3 cloth : source_color = vec3(0.60, 0.17, 0.06);
uniform vec3 thread : source_color = vec3(0.30, 0.08, 0.03);
uniform float weave : hint_range(0.0, 2.0) = 0.6;
uniform float rough : hint_range(0.0, 1.0) = 0.72;
uniform float snow_amount : hint_range(0.0, 1.0) = 0.35;
// How dark the folds are painted, on top of real shading.
uniform float crease : hint_range(0.0, 1.0) = 1.0;
uniform float wear : hint_range(0.0, 1.0) = 0.35;
uniform sampler2D noise_map : hint_default_black, repeat_enable, filter_linear_mipmap;

varying vec3 body_at;
varying vec3 body_n;

void vertex() {
	body_at = VERTEX;
	body_n = NORMAL;
}

float mottled(vec3 p, vec3 w, float s) {
	return texture(noise_map, p.zy * s).r * w.x + texture(noise_map, p.xz * s).r * w.y + texture(noise_map, p.xy * s).r * w.z;
}

void fragment() {
	vec3 w = pow(abs(body_n), vec3(3.0));
	w /= w.x + w.y + w.z;
	float fold = COLOR.r;
	float big = mottled(body_at, w, 1.7);
	float small = mottled(body_at, w, 11.0);
	vec3 c = cloth * mix(mix(1.0, 0.62, crease), mix(1.0, 1.12, crease), smoothstep(0.15, 0.75, fold));
	c *= mix(1.0, 0.72 + 0.56 * big, wear);
	c = mix(c, thread, COLOR.g * 0.8);
	// Fine weave, only up close.
	float near = 1.0 - smoothstep(1.5, 5.5, length(VERTEX));
	vec2 t = (abs(body_n.x) > 0.6 ? body_at.zy : body_at.xy) * 900.0;
	c *= 1.0 + (sin(t.x) * sin(t.y)) * 0.10 * weave * near;
	float snow = smoothstep(0.90, 1.06, COLOR.b * 0.62 + small * 0.50 + mottled(body_at, w, 31.0) * 0.16) * snow_amount * 2.6;
	snow = max(snow, smoothstep(0.80, 0.84, small * 0.62 + mottled(body_at, w, 23.0) * 0.55) * snow_amount * 1.6);
	ALBEDO = mix(c, vec3(0.86, 0.88, 0.92), snow);
	ROUGHNESS = mix(rough + (big - 0.5) * 0.25, 0.9, snow);
	SPECULAR = 0.32;
	RIM = 0.18;
	RIM_TINT = 0.6;
	AO = mix(0.45, 1.0, smoothstep(0.05, 0.6, fold));
	vec3 bump = vec3(dFdx(small), dFdy(small), 0.0);
	NORMAL = normalize(NORMAL - (bump.x * normalize(dFdx(VERTEX)) + bump.y * normalize(dFdy(VERTEX))) * 1.2 * near);
}
