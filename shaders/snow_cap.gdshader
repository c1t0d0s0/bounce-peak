shader_type spatial;
// 上を向いた面に雪を重ねる (material_overlay 用)
uniform float snow_to = 99999.0;
varying vec3 wn;
varying vec3 wp;
void vertex() {
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	VERTEX += NORMAL * 0.006;
}
void fragment() {
	float b = sin(wp.x * 5.0 + sin(wp.z * 4.0)) * sin(wp.z * 6.0 + wp.y * 3.0) * 0.12;
	float s = 1.0 - smoothstep(snow_to - 50.0, snow_to + 50.0, -wp.z);
	ALBEDO = vec3(0.86, 0.90, 0.97);
	ROUGHNESS = 0.85;
	ALPHA = smoothstep(0.45, 0.62, wn.y + b) * s;
}
