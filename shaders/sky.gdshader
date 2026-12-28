shader_type sky;
// Golden hour: coral at the horizon, slate blue overhead, two ridgelines.

uniform vec3 zenith : source_color = vec3(0.20, 0.27, 0.40);
uniform vec3 middle : source_color = vec3(0.56, 0.52, 0.60);
uniform vec3 horizon : source_color = vec3(1.0, 0.60, 0.42);
uniform vec3 far_ridge : source_color = vec3(0.50, 0.46, 0.55);
uniform vec3 near_ridge : source_color = vec3(0.26, 0.29, 0.38);

float hash(float n) {
	return fract(sin(n * 127.1) * 43758.5453);
}

float ridge_noise(float x) {
	float total = 0.0;
	float size = 0.5;
	for (int i = 0; i < 6; i++) {
		float c = floor(x);
		float f = fract(x);
		total += size * mix(hash(c), hash(c + 1.0), f);
		x = x * 2.03 + 11.7;
		size *= 0.5;
	}
	return total;
}

float cloud_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float n = i.x + i.y * 57.0;
	return mix(mix(hash(n), hash(n + 1.0), f.x), mix(hash(n + 57.0), hash(n + 58.0), f.x), f.y);
}

void sky() {
	float up = EYEDIR.y;
	float toward_sun = max(0.0, dot(EYEDIR, LIGHT0_DIRECTION));

	vec3 colour = mix(horizon, middle, smoothstep(0.0, 0.26, up));
	colour = mix(colour, zenith, smoothstep(0.18, 0.75, up));
	colour = mix(colour, middle * 0.85, (1.0 - smoothstep(-0.3, 0.75, toward_sun)) * 0.6);

	vec2 sheet = EYEDIR.xz / (abs(up) + 0.12);
	float cloud = cloud_noise(sheet * vec2(0.9, 2.2)) * 0.55 + cloud_noise(sheet * vec2(2.1, 5.0)) * 0.3
			+ cloud_noise(sheet * vec2(5.0, 11.0)) * 0.15;
	cloud = smoothstep(0.50, 0.78, cloud) * smoothstep(0.02, 0.14, up);
	vec3 cloud_colour = mix(vec3(0.60, 0.50, 0.57), vec3(1.15, 0.62, 0.45), pow(toward_sun, 2.0));
	colour = mix(colour, cloud_colour, cloud * 0.6);

	colour += vec3(1.0, 0.50, 0.26) * pow(toward_sun, 9.0) * 0.55;
	colour += vec3(1.0, 0.72, 0.45) * pow(toward_sun, 160.0) * 1.6;
	if (!AT_CUBEMAP_PASS) {
		colour += LIGHT0_COLOR * smoothstep(0.99955, 0.9998, toward_sun) * 14.0;
	}

	float around = atan(EYEDIR.x, -EYEDIR.z);
	float far_line = (ridge_noise(around * 5.0 + 3.0) - 0.28) * 0.30;
	float near_line = (ridge_noise(around * 3.4 + 40.0) - 0.36) * 0.24;
	vec3 haze = mix(horizon, middle, 0.45);
	if (up < far_line) {
		float facet = ridge_noise(around * 34.0 + up * 46.0);
		vec3 rock = mix(far_ridge * 0.86, far_ridge * 1.22, facet);
		colour = mix(rock, haze, 0.45 + 0.35 * (1.0 - clamp(up / 0.16, 0.0, 1.0)));
		colour += vec3(1.0, 0.50, 0.26) * pow(toward_sun, 14.0) * 0.28;
	}
	if (up < near_line) {
		float facet = ridge_noise(around * 26.0 - up * 60.0);
		vec3 rock = mix(near_ridge * 0.75, near_ridge * 1.45, facet);
		colour = mix(rock, haze, 0.18 + 0.42 * (1.0 - clamp(up / 0.10, 0.0, 1.0)));
		colour += vec3(1.0, 0.50, 0.26) * pow(toward_sun, 20.0) * 0.16;
	}
	if (up < 0.0) {
		// Valley haze, warm under the peaks and cooler below.
		vec3 valley = mix(haze * 0.92, vec3(0.50, 0.50, 0.60), smoothstep(-0.02, -0.35, up));
		colour = mix(colour, valley, smoothstep(0.02, -0.05, up));
	}
	COLOR = colour;
}
