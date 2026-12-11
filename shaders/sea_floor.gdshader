// The flat sea floor under the water, with the bunker lift shafts cut out (see water.gdshader).
shader_type spatial;

uniform vec4 albedo : source_color = vec4(0.14, 0.36, 0.42, 1.0);
uniform vec4 holes[8];
uniform int hole_count = 0;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	for (int i = 0; i < hole_count; i++) {
		vec4 r = holes[i];
		if (world_pos.x > r.x && world_pos.x < r.z && world_pos.z > r.y && world_pos.z < r.w) {
			discard;
		}
	}
	ALBEDO = albedo.rgb;
}
