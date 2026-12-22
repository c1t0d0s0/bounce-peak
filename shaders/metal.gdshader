shader_type spatial;
// 磨いた銀。細かい傷と軽いくすみで回転が見えるようにする
uniform sampler3D noise_tex : repeat_enable, filter_linear_mipmap;
uniform float tone = 1.0; // 雪景色では少し暗くして見失わないようにする
varying vec3 op;
void vertex() { op = VERTEX; }
float h(vec3 p) {
	float big = texture(noise_tex, p * 0.9).r;
	float brushed = texture(noise_tex, p * vec3(1.2, 14.0, 1.2)).r;
	return big * 0.35 + brushed * 0.10;
}
void fragment() {
	float e = 0.012;
	float c = h(op);
	vec3 grad = vec3(h(op + vec3(e, 0.0, 0.0)), h(op + vec3(0.0, e, 0.0)), h(op + vec3(0.0, 0.0, e))) - c;
	vec3 on = normalize(op);
	grad -= on * dot(grad, on);
	vec3 n = normalize(on - grad * 0.55);
	NORMAL = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(n, 0.0)).xyz);
	float tarnish = smoothstep(0.5, 0.72, texture(noise_tex, op * 0.7 + 0.3).r);
	// 回転が分かるよう、継ぎ目の溝を2本入れる
	float seam = smoothstep(0.014, 0.008, abs(op.y)) + smoothstep(0.014, 0.008, abs(op.x));
	seam = clamp(seam, 0.0, 1.0);
	ALBEDO = mix(vec3(0.95, 0.955, 0.965), vec3(0.62, 0.62, 0.63), tarnish * 0.6);
	ALBEDO *= (1.0 - seam * 0.75) * tone;
	METALLIC = 1.0;
	ROUGHNESS = mix(0.09, 0.30, tarnish) + seam * 0.3;
}
