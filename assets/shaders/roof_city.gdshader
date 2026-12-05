shader_type spatial;
// Prosty shader wieżowca: siatka okien liczona w przestrzeni świata.
// Używany przez proceduralne miasto wokół dachu (ENDING 1), więc nie
// potrzebuje UV ani tekstur — liczy się tylko sylwetka i kilka świateł.

uniform vec3 base_color : source_color = vec3(0.055, 0.065, 0.085);
uniform vec3 window_color : source_color = vec3(1.0, 0.68, 0.32);
uniform float window_strength = 0.35;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 n = abs(NORMAL);
	float u = world_pos.x;
	if (n.z > n.x) {
		u = world_pos.z;
	}
	float v = world_pos.y;

	vec2 cell = vec2(u / 2.4, v / 1.7);
	vec2 f = fract(cell);
	float win = step(0.18, f.x) * step(f.x, 0.82) * step(0.22, f.y) * step(f.y, 0.80);

	float hash = fract(sin(floor(cell.x) * 12.9898 + floor(cell.y) * 78.233) * 43758.5453);
	float lit = step(0.68, hash);

	ALBEDO = mix(base_color, window_color * 0.14, win * 0.35);
	EMISSION = window_color * win * lit * window_strength;
	ROUGHNESS = 0.92;
	METALLIC = 0.05;
}
