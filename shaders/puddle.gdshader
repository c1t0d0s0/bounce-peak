shader_type spatial;
// 水たまり。UV は中心が 0、縁が約 1
uniform sampler2D waves : hint_normal, repeat_enable;
varying vec3 wp;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	float a = atan(UV.y, UV.x);
	float edge = 0.90 + 0.07 * sin(a * 3.0 + wp.x * 0.2) + 0.05 * sin(a * 7.0 + wp.z * 0.1);
	float r = length(UV) / edge;
	vec2 n1 = texture(waves, wp.xz * 0.25 + TIME * 0.03).xy * 2.0 - 1.0;
	vec2 n2 = texture(waves, wp.xz * 0.6 - TIME * 0.04).xy * 2.0 - 1.0;
	vec2 n = (n1 + n2) * 0.05;
	float water = 1.0 - smoothstep(0.93, 1.0, r);
	NORMAL = normalize((VIEW_MATRIX * vec4(n.x, 1.0, n.y, 0.0)).xyz);
	ALBEDO = mix(vec3(0.05, 0.035, 0.022), vec3(0.035, 0.045, 0.045), water);
	ROUGHNESS = mix(0.75, 0.04, water);
	SPECULAR = mix(0.2, 0.85, water);
	// 縁は湿った土
	ALPHA = max(water * 0.93, 0.6 * (1.0 - smoothstep(0.95, 1.12, r)));
}
