shader_type canvas_item;
render_mode unshaded;
// アプリアイコン: 角丸の青空に、空と大地を映した銀の玉
uniform sampler2D sky : filter_linear, repeat_enable;

float box(vec2 p, vec2 b, float r) {
	vec2 q = abs(p) - b + r;
	return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}

float ridge(float x) {
	return 0.06 * sin(x * 5.0 + 0.6) + 0.035 * sin(x * 11.0 + 2.0) + 0.012 * sin(x * 27.0);
}

vec3 environment(vec3 d) {
	// 地平線より下は土の道、境目に緑の稜線
	float h = 0.03 + ridge(atan(d.x, d.z) * 0.8) * 0.8;
	vec2 uv = vec2(atan(d.x, -d.z) / TAU + 0.62, acos(clamp(max(d.y, 0.02), -1.0, 1.0)) / PI);
	vec3 s = min(textureLod(sky, uv, 1.0).rgb, vec3(3.0)) * 1.5;
	vec3 green = mix(vec3(0.05, 0.11, 0.03), vec3(0.14, 0.22, 0.07), smoothstep(-0.12, h, d.y));
	vec3 soil = mix(vec3(0.10, 0.075, 0.055), vec3(0.36, 0.29, 0.22), smoothstep(-1.0, -0.15, d.y));
	vec3 g = mix(soil, green, smoothstep(-0.16, -0.10, d.y));
	return mix(g, s, smoothstep(h - 0.012, h + 0.012, d.y));
}

vec4 sample_icon(vec2 p) { // p: -1..1、上が +y
	float m = box(p, vec2(0.805), 0.365);
	if (m > 0.0) {
		float sh = smoothstep(0.10, 0.0, box(p + vec2(0.0, 0.025), vec2(0.805), 0.365));
		return vec4(0.0, 0.0, 0.0, sh * sh * 0.35);
	}
	// 背景: 青空から山並みへ
	vec3 c = mix(vec3(0.26, 0.52, 0.84), vec3(0.02, 0.10, 0.36), smoothstep(-0.35, 0.8, p.y));
	c = mix(vec3(0.20, 0.36, 0.50), c, smoothstep(-0.004, 0.004, p.y + 0.22 - ridge(p.x + 1.7) * 2.2));
	float ground = -0.36 + 0.05 * cos(p.x * 1.6);
	vec3 grass = mix(vec3(0.05, 0.14, 0.03), vec3(0.16, 0.34, 0.08), smoothstep(-0.85, -0.3, p.y));
	c = mix(grass, c, smoothstep(-0.004, 0.004, p.y - ground));
	// 接地影
	vec2 sp = (p - vec2(-0.05, -0.56)) / vec2(0.56, 0.13);
	c *= 1.0 - 0.75 * smoothstep(1.1, 0.2, length(sp));
	// 玉
	vec2 q = (p - vec2(0.0, -0.01)) / 0.585;
	float r2 = dot(q, q);
	if (r2 < 1.0) {
		vec3 n = vec3(q, sqrt(1.0 - r2));
		vec3 d = reflect(vec3(0.0, 0.0, -1.0), n);
		vec3 e = environment(d);
		// 銀らしく見えるよう映り込みの彩度を落とし、明暗を強める
		float l = dot(e, vec3(0.2126, 0.7152, 0.0722));
		e = mix(vec3(l), e, 0.22) * 1.25 + 0.03;
		float f = pow(1.0 - n.z, 4.0);
		c = mix(e * vec3(0.93, 0.95, 0.98), vec3(0.75, 0.82, 0.9), f * 0.55);
		c *= mix(0.72, 1.0, smoothstep(-1.0, -0.1, n.y));
		float hl = max(dot(n, normalize(vec3(-0.42, 0.62, 0.66))), 0.0);
		c += vec3(1.0, 0.98, 0.94) * (pow(hl, 220.0) * 2.2 + pow(hl, 22.0) * 0.28);
	}
	// 縁の光
	c += vec3(0.10) * smoothstep(-0.02, 0.0, m) * smoothstep(-0.2, 0.8, p.y);
	return vec4(c, 1.0);
}

void fragment() {
	vec4 sum = vec4(0.0);
	for (int y = 0; y < 5; y++) {
		for (int x = 0; x < 5; x++) {
			vec2 u = UV + (vec2(float(x), float(y)) / 5.0 - 0.4) / 1024.0;
			vec4 s = sample_icon(vec2(u.x * 2.0 - 1.0, 1.0 - u.y * 2.0));
			s.rgb = s.rgb / (1.0 + max(s.rgb - 0.8, vec3(0.0)) * 0.6); // 白飛びを抑える
			sum += vec4(pow(clamp(s.rgb, 0.0, 1.0), vec3(1.0 / 2.2)) * s.a, s.a);
		}
	}
	sum /= 25.0;
	COLOR = vec4(sum.rgb / max(sum.a, 0.0001), sum.a);
}
