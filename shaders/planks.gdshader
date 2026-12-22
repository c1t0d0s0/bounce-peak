shader_type spatial;
// 風雨にさらされた木材。板ごとに色が少し違う
uniform bool along_z = false; // 角材は長さ方向が Z
varying vec3 lp;
varying float tone;
void vertex() {
	vec3 o = MODEL_MATRIX[3].xyz;
	tone = fract(sin(dot(o.xz, vec2(12.9898, 78.233))) * 43758.5453);
	lp = VERTEX * vec3(length(MODEL_MATRIX[0].xyz), 1.0, 1.0) + tone * 37.0;
}
void fragment() {
	vec3 lp2 = along_z ? lp.zyx : lp;
	float wav = sin(lp2.x * 1.3 + lp2.z * 9.0) * 0.5;
	float grain = sin((lp2.z + lp2.y) * 60.0 + wav * 5.0 + sin(lp2.x * 4.0)) * 0.5 + 0.5;
	float fade = clamp(1.0 - length(VERTEX) * 0.05, 0.0, 1.0);
	grain = mix(0.5, grain, fade);
	vec3 c = mix(vec3(0.23, 0.155, 0.095), vec3(0.40, 0.30, 0.20), tone);
	ALBEDO = c * mix(0.75, 1.12, grain);
	ROUGHNESS = 0.85;
	SPECULAR = 0.25;
}
