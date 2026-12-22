shader_type spatial;
// 丸太の切り口 (年輪)
varying vec3 op;

void vertex() {
	op = VERTEX;
}

void fragment() {
	vec2 p = op.xz + 0.02 * vec2(sin(op.z * 9.0), cos(op.x * 8.0));
	float r = length(p - vec2(0.05, -0.03));
	float ring = 0.5 + 0.5 * sin(r * 90.0);
	float crack = smoothstep(0.02, 0.0, abs(p.x * 0.7 + p.y)) * step(r, 0.45);
	ALBEDO = mix(vec3(0.50, 0.32, 0.16), vec3(0.66, 0.47, 0.27), ring) * (1.0 - crack * 0.6);
	ALBEDO *= mix(1.0, 0.35, smoothstep(0.66, 0.72, r));
	ROUGHNESS = 0.85;
}
