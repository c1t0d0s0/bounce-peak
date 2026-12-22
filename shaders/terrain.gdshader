shader_type spatial;
// UV2.x = その地点の道の半幅, UV2.y = 1 なら橋の下で道なし
// UV.x = 道の中心からの距離, UV.y = スタートからの距離
// WebGL 2 で使える画像は 16 枚まで (影や空の分も含む)。Web 版は質感の画像を定数にし、法線を共用する
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
#define LITE
#endif
uniform sampler2D grass_diff : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D forest_diff : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D dirt_diff : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D dirt_nor : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_diff : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_nor : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D asphalt_diff : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D macro_noise : filter_linear_mipmap, repeat_enable;
#ifndef LITE
uniform sampler2D grass_nor : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grass_arm : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform sampler2D forest_nor : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D forest_arm : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform sampler2D dirt_arm : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform sampler2D rock_arm : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform sampler2D asphalt_nor : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D asphalt_arm : hint_default_white, filter_linear_mipmap, repeat_enable;
#define ARM(tex, uv, lite) texture(tex, uv).rgb
#define NOR(tex, uv) texture(tex, uv).rgb
#else
#define ARM(tex, uv, lite) lite
// 質感画像の平均値 (陰り, 粗さ, 金属度)
#define LITE_GRASS vec3(0.74, 0.69, 0.0)
#define LITE_FOREST vec3(0.89, 0.87, 0.0)
#define LITE_DIRT vec3(0.86, 0.90, 0.0)
#define LITE_ROCK vec3(0.97, 0.84, 0.0)
#define LITE_ASPHALT vec3(0.72, 0.77, 0.0)
#define NOR(tex, uv) texture(dirt_nor, uv).rgb
#endif
uniform vec3 grass_tint = vec3(1.0);
uniform float snow_to = -9999.0;
uniform float asphalt_from = 700.0;
uniform float forest_from = 370.0;
uniform float goal = 1180.0;
uniform float road_end = 1300.0;

varying vec3 wp;
varying vec3 wn;

void vertex() {
	wp = VERTEX;
	wn = NORMAL;
}

vec3 unpack_n(vec3 t) { return t * 2.0 - 1.0; }

void fragment() {
	vec3 n = normalize(wn);
	float l = abs(UV.x);
	float d = UV.y;
	float half_width = UV2.x;
	float dist = length(VERTEX);
	float m1 = texture(macro_noise, wp.xz * 0.004).r;
	float m2 = texture(macro_noise, wp.xz * 0.021).r;
	float m3 = texture(macro_noise, wp.xz * 0.11).r;

	vec2 uv = wp.xz / 3.2;
	// 同じ模様の繰り返しを目立たなくするため、回転した大きい縮尺を重ねる
	vec2 uv2 = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8)) * wp.xz / 11.0;
	float far_mix = mix(0.35, 0.75, smoothstep(15.0, 120.0, dist));

	// 草と林床
	vec3 g = mix(texture(grass_diff, uv).rgb, texture(grass_diff, uv2).rgb, far_mix);
	// 枯葉混じりの写真なので、明暗の模様を残して緑に寄せる
	float gl = dot(g, vec3(0.3, 0.6, 0.1));
	vec3 green = gl * mix(vec3(0.72, 0.86, 0.20), vec3(0.42, 0.74, 0.15), smoothstep(0.35, 0.65, m2));
	g = mix(g * 0.6, green, 0.82) * mix(0.62, 1.05, m1) * grass_tint;
	vec3 g_n = NOR(grass_nor, uv);
	vec3 g_a = ARM(grass_arm, uv, LITE_GRASS);
	vec3 f = mix(texture(forest_diff, uv).rgb, texture(forest_diff, uv2).rgb, far_mix);
	vec3 f_n = NOR(forest_nor, uv);
	vec3 f_a = ARM(forest_arm, uv, LITE_FOREST);
	float forest_zone = smoothstep(forest_from - 40.0, forest_from + 30.0, d) * (1.0 - smoothstep(goal - 220.0, goal - 120.0, d));
	float fw = smoothstep(0.45, 0.6, m2 * 0.6 + m3 * 0.4 + forest_zone * 0.13 - 0.04) * (1.0 - smoothstep(90.0, 250.0, l) * 0.8);
	fw *= mix(0.35, 1.0, forest_zone);
	vec3 alb = mix(g, f, fw);
	vec3 nt = mix(g_n, f_n, fw);
	vec3 arm = mix(g_a, f_a, fw);

	// 土 (道と、ところどころ草の剥げた場所)
	vec2 duv = wp.xz / 4.0;
	vec3 dt = mix(texture(dirt_diff, duv).rgb, texture(dirt_diff, uv2).rgb, 0.3) * mix(0.75, 1.0, m2);
	float is_asphalt = smoothstep(-1.2, 1.2, d - asphalt_from + (m3 - 0.5) * 5.0);
	float edge = half_width + (m3 - 0.5) * 2.6 + (m2 - 0.5) * 1.5;
	float on_road = 1.0 - smoothstep(road_end - 4.0, road_end, d);
	on_road *= smoothstep(-25.0, -15.0, d) * (1.0 - UV2.y);
	float dw = (1.0 - smoothstep(edge - 0.3, edge + 1.1, l)) * on_road;
	dw = max(dw, smoothstep(0.66, 0.74, m2 * 0.5 + m3 * 0.5) * 0.8);
	// 草の高い部分から先に残るよう、質感の明暗で境目を崩す
	dw = smoothstep(0.25, 0.75, dw + (dot(g, vec3(0.5)) - 0.15) * 0.6 * dw * (1.0 - dw) * 4.0);
	// わだち
	float rut = exp(-pow((l - 1.7) / 0.55, 2.0)) * (1.0 - is_asphalt);
	dt *= 1.0 - 0.2 * rut;
	alb = mix(alb, dt, dw);
	nt = mix(nt, texture(dirt_nor, duv).rgb, dw);
	arm = mix(arm, ARM(dirt_arm, duv, LITE_DIRT), dw);

	// 岩肌 (急斜面はトライプラナー)
	float steep = smoothstep(0.80, 0.66, n.y + (m3 - 0.5) * 0.14);
	if (steep > 0.001) {
		vec3 bw = pow(abs(n), vec3(4.0));
		bw /= bw.x + bw.y + bw.z;
		vec3 rp = wp / 5.0;
		vec3 ra = texture(rock_diff, rp.zy).rgb * bw.x + texture(rock_diff, rp.xz).rgb * bw.y + texture(rock_diff, rp.xy).rgb * bw.z;
		vec3 rn = texture(rock_nor, rp.zy).rgb * bw.x + texture(rock_nor, rp.xz).rgb * bw.y + texture(rock_nor, rp.xy).rgb * bw.z;
		// 大きさの違う模様と地層の濃淡を重ね、繰り返しを目立たなくする
		vec3 rq = wp.yzx / 17.0 + 0.37;
		vec3 rb = texture(rock_diff, rq.xy).rgb * bw.x + texture(rock_diff, rq.yz).rgb * bw.y + texture(rock_diff, rq.xz).rgb * bw.z;
		ra = mix(ra, rb, 0.6);
		float strata = texture(macro_noise, vec2(wp.y * 0.05 + m2 * 0.10, (wp.x + wp.z) * 0.006)).r;
		float blot = texture(macro_noise, vec2((wp.x - wp.z) * 0.03, wp.y * 0.05)).r;
		ra *= mix(0.72, 1.18, smoothstep(0.3, 0.7, strata)) * mix(0.65, 1.25, smoothstep(0.3, 0.7, blot));
		ra = mix(vec3(dot(ra, vec3(0.3, 0.6, 0.1))), ra, 0.35) * 1.7;
		vec3 rr = ARM(rock_arm, rp.xz, LITE_ROCK);
		alb = mix(alb, ra, steep);
		nt = mix(nt, rn, steep);
		arm = mix(arm, rr, steep);
	}

	// アスファルト道路と白線
	float aw = (1.0 - smoothstep(half_width - 0.25, half_width - 0.05, l + (m3 - 0.5) * 0.25)) * is_asphalt * on_road;
	aw *= smoothstep(0.7, 0.8, n.y);
	if (aw > 0.001) {
		vec2 auv = wp.xz / 3.0;
		vec3 as = texture(asphalt_diff, auv).rgb;
		float wear = smoothstep(0.25, 0.5, as.g + (m3 - 0.4) * 0.5);
		as *= mix(0.62, 0.95, m2);
		float fwl = fwidth(UV.x);
		float side_line = 1.0 - smoothstep(0.07, 0.07 + fwl, abs(l - (half_width - 0.6)));
		float centre = (1.0 - smoothstep(0.07, 0.07 + fwl, l)) * step(0.45, fract(d / 9.0));
		as = mix(as, vec3(0.78), max(side_line, centre) * mix(0.55, 0.95, wear));
		alb = mix(alb, as, aw);
		nt = mix(nt, NOR(asphalt_nor, auv), aw);
		arm = mix(arm, ARM(asphalt_arm, auv, LITE_ASPHALT), aw);
	}

	// 雪。道の上は踏み固められて少し暗く、わだちから土がのぞく
	float sn = 1.0 - smoothstep(snow_to - 50.0, snow_to + 50.0, d + (m2 - 0.5) * 70.0 + (m3 - 0.5) * 25.0);
	if (sn > 0.001) {
		float cover = sn * smoothstep(0.58, 0.76, n.y + (m3 - 0.5) * 0.25);
		float road = (1.0 - smoothstep(edge - 1.0, edge + 0.4, l)) * on_road;
		float track = exp(-pow((l - 1.7) / 0.5, 2.0)) * smoothstep(0.42, 0.6, m3);
		vec3 sc = vec3(0.80, 0.85, 0.93) * mix(0.9, 1.05, m2);
		sc = mix(sc, vec3(0.55, 0.60, 0.68) * mix(0.85, 1.1, m3), road);
		cover *= 1.0 - road * (0.12 + 0.5 * track);
		alb = mix(alb, sc, cover);
		nt = mix(nt, vec3(0.5) + (nt - 0.5) * mix(0.15, 0.6, road), cover);
		arm = mix(arm, vec3(1.0, 0.8, 0.0), cover * 0.8);
	}

	vec3 tn = unpack_n(nt);
	float ns = mix(1.0, 0.35, smoothstep(30.0, 200.0, dist));
	vec3 wnn = normalize(n + (vec3(tn.x, 0.0, -tn.y)) * ns);
	NORMAL = normalize((VIEW_MATRIX * vec4(wnn, 0.0)).xyz);
	ALBEDO = alb;
	AO = arm.r;
	AO_LIGHT_AFFECT = 0.3;
	ROUGHNESS = max(arm.g, 0.45);
	SPECULAR = 0.3;
}
