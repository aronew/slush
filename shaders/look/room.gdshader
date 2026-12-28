shader_type spatial;
// A window with a room behind it that is not really there: the eye's ray is
// carried on into a box and shaded where it would land. Some are dark, some have
// curtains or blinds. As a shop: deeper, brighter, with stocked shelves.
// The model's own axes are used: x along the wall, y up from the floor, z out.
render_mode cull_disabled;

uniform bool shop = false;
uniform vec3 room = vec3(3.4, 3.1, 3.8);
uniform float power = 1.0;
uniform float dark_share = 0.34;
uniform vec3 lamp : source_color = vec3(1.0, 0.66, 0.36);

varying vec3 at;
varying vec3 eye;
varying flat vec3 key;

void vertex() {
	at = VERTEX;
	eye = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz;
	key = floor(MODEL_MATRIX[3].xyz * 7.0 + 0.5);
}

float hash(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

vec3 shelves(vec2 p, float salt, vec3 base) {
	vec2 cell = vec2(floor(p.x / 0.19), floor(p.y / 0.42));
	vec2 in_cell = vec2(fract(p.x / 0.19), fract(p.y / 0.42) * 0.42);
	float r = hash(cell + salt);
	float tall = 0.16 + 0.20 * hash(cell + salt + 9.0);
	vec3 goods = mix(vec3(0.46, 0.17, 0.11), vec3(0.15, 0.21, 0.24), step(0.16, r));
	goods = mix(goods, vec3(0.58, 0.51, 0.41), step(0.38, r));
	goods = mix(goods, vec3(0.13, 0.10, 0.09), step(0.62, r));
	goods = mix(goods, base * 0.35, step(0.80, r));
	float item = step(0.03, in_cell.y) * step(in_cell.y, tall) * step(0.08, in_cell.x) * step(in_cell.x, 0.92);
	return mix(base * (in_cell.y < 0.03 ? 1.0 : 0.30), goods, item);
}

void fragment() {
	vec2 id = vec2(key.x + key.z * 1.7, key.y * 1.3 + key.z);
	float mood = hash(id);
	bool stocked = hash(id + 1.0) > 0.5;
	vec3 dir = normalize(at - eye);
	dir.z = min(dir.z, -0.05);
	vec3 size = room;
	vec3 wall_at = vec3(sign(dir.x) * size.x * 0.5, dir.y > 0.0 ? size.y : 0.0, -size.z);
	vec3 t = (wall_at - at) / (abs(dir) * sign(dir) + 1e-5);
	float reach = min(t.x, min(t.y, t.z));
	vec3 hit = at + dir * reach;

	vec3 paint = mix(vec3(0.62, 0.42, 0.28), vec3(0.50, 0.46, 0.44), hash(id + 2.0));
	paint = mix(paint, vec3(0.34, 0.42, 0.42), step(0.72, hash(id + 4.0)));
	vec3 bulb = vec3((hash(id + 5.0) - 0.5) * size.x * 0.5, size.y - 0.55, -size.z * (0.35 + 0.3 * hash(id + 6.0)));
	vec3 c;
	if (reach == t.z) {
		c = paint;
		if (shop) {
			c = stocked ? shelves(hit.xy, id.x, vec3(0.42, 0.26, 0.15)) : paint;
			vec2 p = hit.xy - vec2((hash(id + 7.0) - 0.5) * 1.6, 1.7);
			if (!stocked && abs(p.x) < 0.75 && abs(p.y) < 0.42) c = abs(p.x) > 0.70 || abs(p.y) > 0.37 ? vec3(0.08) : vec3(0.14, 0.17, 0.16);
		} else {      // a picture and a doorway
			vec2 p = hit.xy - vec2((hash(id + 7.0) - 0.5) * 1.8, 1.65);
			if (abs(p.x) < 0.42 && abs(p.y) < 0.30) c = mix(vec3(0.75, 0.30, 0.18), vec3(0.16, 0.22, 0.28), hash(id + 8.0));
			p = hit.xy - vec2(size.x * 0.32 * (hash(id + 9.0) > 0.5 ? 1.0 : -1.0), 1.0);
			if (abs(p.x) < 0.42 && p.y < 1.05) c = vec3(0.09, 0.06, 0.05);
		}
	} else if (reach == t.x) {
		c = shop && stocked ? shelves(hit.zy, id.y, vec3(0.42, 0.26, 0.15)) : paint * 0.85;
	} else if (dir.y > 0.0) {
		c = vec3(0.80, 0.74, 0.66);
	} else {
		c = vec3(0.26, 0.15, 0.09);
	}
	float away = distance(hit, bulb);
	vec3 light = lamp * (0.16 + 1.7 / (1.0 + away * away * 1.1));
	vec3 inside = c * light;

	// Things standing in the room, as shapes on one plane part way back.
	float depth_ = shop ? -0.75 : -1.5;
	vec3 mid = at + dir * ((depth_ - at.z) / dir.z);
	if (reach > (depth_ - at.z) / dir.z && abs(mid.x) < size.x * 0.5) {
		if (shop) {
			float i = floor(mid.x / 0.34);
			float tall = 0.35 + 0.95 * hash(vec2(i, id.y)) * step(0.25, hash(vec2(i + 5.0, id.x)));
			float u = abs(fract(mid.x / 0.34) - 0.5);
			if (mid.y < tall + 0.25 && u < 0.36 * (1.0 - 0.4 * step(tall, mid.y))) {
				vec3 goods = mix(vec3(0.42, 0.16, 0.10), vec3(0.50, 0.44, 0.36), hash(vec2(i, id.y + 3.0)));
				inside = mix(goods, vec3(0.05, 0.06, 0.07), step(0.45, hash(vec2(i + 2.0, id.y)))) * lamp * 0.55;
			}
		} else {
			float sofa = (hash(id + 11.0) - 0.5) * 1.6;
			if (abs(mid.x - sofa) < 0.8 && mid.y < 0.85) inside *= 0.18;
			vec2 s = mid.xy - vec2(sofa + (hash(id + 12.0) > 0.5 ? 1.05 : -1.05), 1.45);
			if (abs(s.x) < 0.02 && s.y < 0.0) inside *= 0.2;
			float shade = step(abs(s.x), 0.20 - s.y * 0.25) * step(abs(s.y), 0.15);
			inside += lamp * (shade * 1.6 + 0.35 * exp(-dot(s, s) * 5.0)) * step(0.4, hash(id + 13.0));
		}
	}
	if (shop) {       // lamps hanging in a row
		vec3 up = at + dir * ((-1.7 - at.z) / dir.z);
		vec2 s = vec2(fract(up.x / 0.85 + 0.5) - 0.5, (up.y - 2.35) / 0.85);
		inside += lamp * (2.2 * smoothstep(0.16, 0.12, length(s)) + 0.35 * exp(-dot(s, s) * 14.0));
	} else {
		float cover = hash(id + 20.0);
		float edge = abs(at.x) / 0.6;
		float folds = 0.75 + 0.25 * sin(at.x * 46.0);
		vec3 cloth = mix(vec3(0.70, 0.48, 0.34), vec3(0.62, 0.22, 0.15), step(0.6, hash(id + 21.0))) * lamp * 0.42 * folds;
		if (cover < 0.45) {
			inside = mix(inside, cloth, smoothstep(0.50 + cover * 0.7, 0.52 + cover * 0.7, edge));
		} else if (cover < 0.68) {        // blinds, pulled part of the way down
			float down = 2.75 - (cover - 0.45) * 7.5;
			float slat = smoothstep(0.2, 0.5, abs(fract(at.y * 16.0) - 0.5) * 2.0);
			inside = mix(inside, vec3(0.80, 0.66, 0.50) * lamp * (0.18 + 0.36 * slat), step(down, at.y) * 0.92);
		}
		if (mood < dark_share) inside *= 0.035;
		else inside *= mix(0.55, 1.25, hash(id + 30.0));
	}
	ALBEDO = vec3(0.012);
	ROUGHNESS = 0.06;
	SPECULAR = 0.55;
	EMISSION = inside * power;
}
