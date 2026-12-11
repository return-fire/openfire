// The flat sea floor under the water, with the bunker lift shafts cut out (see water.gdshader). Unshaded: it is flat
// and mostly under 90%-opaque water, so lighting and soft-shadow filtering it every frame bought nothing. `albedo` is
// the colour the lit floor (0.14, 0.36, 0.42) came out under the match's sun and ambient (`Game._build_environment`),
// measured, so it looks the same.
shader_type spatial;
render_mode unshaded;

uniform vec4 albedo : source_color = vec4(0.2101, 0.4176, 0.4624, 1.0);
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
