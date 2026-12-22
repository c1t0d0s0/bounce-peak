shader_type spatial;
uniform vec2 cells = vec2(48.0, 8.0);

void fragment() {
	vec2 c = floor(UV * cells);
	ALBEDO = mix(vec3(0.02), vec3(0.85), mod(c.x + c.y, 2.0));
	ROUGHNESS = 0.6;
}
