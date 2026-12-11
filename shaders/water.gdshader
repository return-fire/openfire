// Faceted low-poly sea: rolling vertex waves, flat per-face normals, a depth tint in the original's teals (shallow
// and deep, as its water tiles come out under our light), a soft light band where it meets the shore (the original's
// surf, no white line) and the ground's fine grain (`terrain.gdshader`).
shader_type spatial;
render_mode blend_mix, cull_back, depth_draw_opaque, specular_schlick_ggx;

uniform vec4 shallow_color : source_color = vec4(0.24, 0.56, 0.63, 0.6);
uniform vec4 deep_color : source_color = vec4(0.13, 0.4, 0.46, 0.9);
uniform vec4 foam_color : source_color = vec4(0.58, 0.8, 0.78, 0.7);
uniform float wave_height = 0.09;
uniform float depth_range = 1.6;
uniform float foam_width = 0.25;
uniform float speckle = 0.16;
uniform sampler2D grain : filter_nearest, repeat_enable;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
// Bunker lift shafts cut through the sea level: world (min x, min z, max x, max z) of each opening.
uniform vec4 holes[8];
uniform int hole_count = 0;

varying vec3 world_pos;

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_pos = w;
	float h = sin(w.x * 0.33 + TIME * 1.1) * 0.5
		+ cos(w.z * 0.29 + TIME * 0.9) * 0.5
		+ sin((w.x + w.z) * 0.61 + TIME * 1.7) * 0.3;
	VERTEX.y += h * wave_height;
}

// View-space depth of whatever the depth buffer holds at screen point `uv`: the floor under the water, or anything
// standing in front of it.
float floor_z(vec2 uv, mat4 inv_proj) {
	float d = texture(depth_tex, uv).r;
	vec4 v = inv_proj * vec4(uv * 2.0 - 1.0, d, 1.0);
	return v.z / v.w;
}

void fragment() {
	for (int i = 0; i < hole_count; i++) {
		vec4 r = holes[i];
		if (world_pos.x > r.x && world_pos.x < r.z && world_pos.z > r.y && world_pos.z < r.w) {
			discard;
		}
	}
	NORMAL = normalize(cross(dFdy(VERTEX), dFdx(VERTEX)));
	// How far below the surface the floor lies: the tint deepens with it, and the shore (about 0) gets foam.
	float raw = VERTEX.z - floor_z(SCREEN_UV, INV_PROJECTION_MATRIX);
	// With MSAA the water is still shaded on the edge pixels of anything in front of it (a vehicle, a palm, a tower),
	// but the depth there is the object's own, in front of the surface. Read as shore, that drew a white foam outline
	// round the object. Take the depth from a neighbouring pixel instead, or call it deep water if all four are
	// covered too.
	if (raw < 0.0) {
		vec2 px = 1.0 / VIEWPORT_SIZE;
		raw = max(max(VERTEX.z - floor_z(SCREEN_UV + vec2(px.x, 0.0), INV_PROJECTION_MATRIX),
				VERTEX.z - floor_z(SCREEN_UV - vec2(px.x, 0.0), INV_PROJECTION_MATRIX)),
			max(VERTEX.z - floor_z(SCREEN_UV + vec2(0.0, px.y), INV_PROJECTION_MATRIX),
				VERTEX.z - floor_z(SCREEN_UV - vec2(0.0, px.y), INV_PROJECTION_MATRIX)));
		if (raw < 0.0) {
			raw = depth_range;
		}
	}
	float depth = clamp(raw, 0.0, 100.0);
	float t = smoothstep(0.0, depth_range, depth);
	vec4 col = mix(shallow_color, deep_color, t);
	float foam = 1.0 - smoothstep(0.0, foam_width, depth);
	float n = texture(grain, world_pos.xz * 0.125).r;
	ALBEDO = mix(col.rgb, foam_color.rgb, foam) * (1.0 + (n - 0.5) * speckle);
	ALPHA = mix(col.a, foam_color.a, foam);
	ROUGHNESS = 0.12;
	SPECULAR = 0.6;
}
