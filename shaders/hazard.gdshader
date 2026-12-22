shader_type spatial;
uniform float stripes = 14.0;

void fragment() {
	float s = step(0.5, fract(UV.x * stripes + UV.y * 1.2));
	ALBEDO = mix(vec3(0.02), vec3(0.85, 0.52, 0.02), s);
	ROUGHNESS = 0.7;
}
