shader_type spatial;
uniform sampler2D waves : hint_normal, repeat_enable;
varying vec3 wp;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec2 a = texture(waves, wp.xz * 0.12 + vec2(TIME * 0.12, 0.0)).xy * 2.0 - 1.0;
	vec2 b = texture(waves, wp.xz * 0.31 + vec2(TIME * 0.2, TIME * 0.03)).xy * 2.0 - 1.0;
	vec3 n = normalize(vec3((a.x + b.x) * 0.35, 1.0, (a.y + b.y) * 0.35));
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	ALBEDO = vec3(0.03, 0.09, 0.09);
	ROUGHNESS = 0.06;
	SPECULAR = 0.6;
	ALPHA = 0.88;
}
