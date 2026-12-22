shader_type sky;
// 実写 HDRI の空。太陽の明るさは DirectionalLight3D が担うので、ここでは上限を掛ける
uniform sampler2D panorama : filter_linear, source_color, hint_default_black, repeat_enable;
uniform float yaw = 0.0;
uniform float energy = 1.0;
uniform float saturation = 1.2;
uniform vec3 horizon = vec3(1.0);
uniform vec3 zenith = vec3(1.0);

void sky() {
	vec3 e = EYEDIR;
	float a = atan(e.x, -e.z) + yaw;
	vec2 uv = vec2(a / TAU + 0.5, acos(clamp(e.y, -1.0, 1.0)) / PI);
	vec3 col = textureLod(panorama, uv, 0.0).rgb;
	float limit = AT_CUBEMAP_PASS ? 6.0 : 30.0;
	col = min(col, vec3(limit)) * energy;
	// 青空をやや深く
	float l = dot(col, vec3(0.2126, 0.7152, 0.0722));
	COLOR = max(mix(vec3(l), col, saturation) * mix(horizon, zenith, smoothstep(0.0, 0.55, e.y)), vec3(0.0));
}
