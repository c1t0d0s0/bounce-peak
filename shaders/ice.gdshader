shader_type spatial;
// 凍った路面
varying vec3 wp;
float h(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float cell(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p);
	float a = 9.0; float b = 9.0;
	for (int y = -1; y <= 1; y++) for (int x = -1; x <= 1; x++) {
		vec2 g = vec2(float(x), float(y));
		float d = length(g + vec2(h(i + g), h(i + g + 17.0)) - f);
		if (d < a) { b = a; a = d; } else if (d < b) { b = d; }
	}
	return b - a;
}
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	float ang = atan(UV.y, UV.x);
	float r = length(UV) / (0.92 + 0.06 * sin(ang * 4.0 + wp.x) + 0.04 * sin(ang * 9.0));
	vec2 q = wp.xz + 0.35 * vec2(sin(wp.z * 2.3), cos(wp.x * 1.9));
	float crack = 1.0 - smoothstep(0.0, 0.016, cell(q * 0.4));
	float frost = h(floor(wp.xz * 60.0)) * 0.5 + 0.5 * sin(wp.x * 1.1 + sin(wp.z * 0.8)) * sin(wp.z * 0.9);
	float fine = 1.0 - smoothstep(0.0, 0.03, cell(q * 1.4 + 4.0));
	vec3 c = mix(vec3(0.16, 0.36, 0.50), vec3(0.42, 0.62, 0.74), clamp(frost * 0.5 + 0.35, 0.0, 1.0));
	ALBEDO = mix(c, vec3(0.85, 0.93, 0.98), max(crack * 0.45, fine * 0.14));
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	ROUGHNESS = 0.08 + crack * 0.4;
	SPECULAR = 0.75;
	ALPHA = 0.94 * (1.0 - smoothstep(0.86, 1.03, r));
}
