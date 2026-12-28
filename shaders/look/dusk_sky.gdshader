shader_type sky;
// A photographed dusk, lifted so its glow sits behind the ridge, then graded
// toward the pink and slate of the mockups.

uniform sampler2D photo : filter_linear, repeat_enable, hint_default_black;
uniform float sun_turn = 0.311;       // radians right of straight ahead
uniform float sun_height = 0.1745;     // radians
uniform float lift = 0.12;
uniform float energy = 1.0;
uniform vec3 high_tint : source_color = vec3(0.50, 0.70, 0.93);
uniform vec3 low_tint : source_color = vec3(0.98, 0.70, 0.62);
uniform vec3 cloud_pink : source_color = vec3(1.0, 0.56, 0.52);
uniform float glow = 1.0;
// The browser build keeps the photo as an ordinary picture: the square root of the
// light, over this much. Zero when it is the real thing.
uniform float packed = 0.0;

const float COVER = 1088.0 / 2048.0;

vec3 photo_at(vec3 dir) {
	float turn = atan(dir.x, -dir.z) - sun_turn;
	float up = asin(clamp(dir.y, -1.0, 1.0)) - lift * exp(-max(dir.y, 0.0) * 1.2);
	vec3 c = textureLod(photo, vec2(0.5 + turn / TAU, clamp((0.5 - up / PI) / COVER, 0.002, 0.985)), 0.0).rgb;
	return packed > 0.0 ? c * c * packed : c;
}

void sky() {
	vec3 c = photo_at(EYEDIR);
	float light = dot(c, vec3(0.3, 0.59, 0.11));
	float height = clamp(EYEDIR.y, 0.0, 1.0);
	vec3 sun = vec3(sin(sun_turn) * cos(sun_height), sin(sun_height), -cos(sun_turn) * cos(sun_height));
	float toward = max(dot(EYEDIR, sun), 0.0);
	vec3 grade = mix(low_tint, high_tint, smoothstep(0.04, 0.40, height + (1.0 - toward) * 0.55));
	c = mix(vec3(light), c, 1.25) * grade;
	// Clouds are the parts brighter than the sky around them: warm their bellies.
	vec3 soft = photo_at(normalize(EYEDIR + vec3(0.03, 0.05, 0.0)));
	float cloud = clamp((light - dot(soft, vec3(0.3, 0.59, 0.11))) * 2.2, 0.0, 1.0);
	c += cloud_pink * cloud * 0.9 * pow(toward, 1.5);
	if (AT_CUBEMAP_PASS) {
		// Reflections get the sky without the sun: the sun lamp already shines.
		float grey = dot(c, vec3(0.3, 0.59, 0.11));
		c = mix(vec3(grey), min(c, vec3(0.9)), 0.45);
	} else {
		c += vec3(1.0, 0.55, 0.30) * (pow(toward, 34.0) * 0.30 + pow(toward, 420.0) * 1.0) * glow;
		c += vec3(1.0, 0.78, 0.52) * smoothstep(0.99988, 0.99996, toward) * 22.0 * glow;
	}
	COLOR = max(c, vec3(0.0)) * energy;
}
