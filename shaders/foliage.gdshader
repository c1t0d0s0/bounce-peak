shader_type spatial;
render_mode cull_disabled, alpha_to_coverage;
// 木の枝葉・草・低木の共通シェーダー (透過は別画像)
uniform sampler2D diff : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D alpha_map : filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec3 tint : source_color = vec3(1.0);
uniform float gain = 1.0;
uniform float sway = 0.0;       // 揺れ幅 (m)
uniform float sway_height = 10.0;
uniform float up_normal = 0.0;  // 1 で法線を上向きに (草が地面になじむ)
uniform float translucency = 0.4;
uniform float tex_size = 1024.0;
uniform float lod_boost = 0.45;
uniform bool black_background = false; // 余白が黒い画像は、縮小時の黒ずみを透過率で割り戻す
uniform vec3 season = vec3(1.0); // 季節の色
uniform float snow_to = -9999.0;  // ここまで雪をかぶる (スタートからの距離)
varying float snow;
varying float shade;
varying vec3 hue;

void vertex() {
	vec3 o = MODEL_MATRIX[3].xyz;
	float r = fract(sin(dot(o.xz, vec2(12.9898, 78.233))) * 43758.5453);
	float r2 = fract(r * 91.7);
	hue = mix(vec3(0.82, 0.9, 0.85), vec3(1.15, 1.08, 0.8), r) * mix(0.8, 1.15, r2);
	hue *= mix(vec3(1.0), season, mix(0.45, 1.0, smoothstep(0.1, 0.6, fract(r * 37.3))));
	snow = 1.0 - smoothstep(snow_to - 50.0, snow_to + 50.0, -o.z);
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float k = clamp(VERTEX.y / sway_height, 0.0, 1.0);
	float ph = TIME * 1.5 + o.x * 0.3 + o.z * 0.25;
	vec3 off = vec3(sin(ph) + 0.4 * sin(ph * 2.7 + w.y), 0.0, cos(ph * 0.8)) * sway * k * k;
	VERTEX += (inverse(mat3(MODEL_MATRIX)) * off);
	shade = COLOR.r;
	vec3 up = normalize(inverse(mat3(MODEL_MATRIX)) * vec3(0.0, 1.0, 0.0));
	NORMAL = normalize(mix(NORMAL, up, up_normal));
}

void fragment() {
	float a = texture(alpha_map, UV).r;
	vec3 col = texture(diff, UV).rgb;
	if (black_background) { col /= clamp(a, 0.12, 1.0); }
	// 縮小ミップで葉が痩せるのを補正
	vec2 dx = dFdx(UV) * tex_size;
	vec2 dy = dFdy(UV) * tex_size;
	float lod = max(0.0, 0.5 * log2(max(dot(dx, dx), dot(dy, dy))));
	a *= 1.0 + lod * lod_boost;
	ALPHA = clamp((a - 0.4) / max(fwidth(a), 0.001) + 0.5, 0.0, 1.0);
	ALPHA_SCISSOR_THRESHOLD = 0.3;
	if (!FRONT_FACING) { NORMAL = -NORMAL; }
	vec3 base = col * tint * hue * gain * shade;
	if (snow > 0.01) {
		float lum = dot(texture(diff, UV).rgb, vec3(0.33));
		float up = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).y;
		base = mix(base, vec3(0.80, 0.85, 0.93), snow * clamp(0.28 + up * 0.5 + lum * 0.8, 0.0, 0.88));
	}
	ALBEDO = base;
	ROUGHNESS = 0.75;
	SPECULAR = 0.2;
	BACKLIGHT = ALBEDO * translucency;
}
