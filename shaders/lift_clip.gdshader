// A vehicle riding the bunker lift: the shared vertex-colour look (`MeshKit.material`), with everything outside the
// shaft opening cut away, so the hull, barrel or rotors never show over the ground round the pad (the original
// clips its sprites to the pit the same way).
shader_type spatial;
render_mode specular_disabled;

// World x/z of the opening: (min x, min z, max x, max z).
uniform vec4 clip_rect;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	if (world_pos.x < clip_rect.x || world_pos.x > clip_rect.z || world_pos.z < clip_rect.y || world_pos.z > clip_rect.w) {
		discard;
	}
	vec3 c = COLOR.rgb;
	ALBEDO = mix(pow((c + vec3(0.055)) / 1.055, vec3(2.4)), c / 12.92, lessThan(c, vec3(0.04045)));
	ROUGHNESS = 0.92;
}
